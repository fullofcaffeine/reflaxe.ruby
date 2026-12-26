# Ruby Compiler Correctness Contract

RubyHx must fail closed when a typed Haxe construct has no supported Ruby
representation. Emitting `nil`, a TODO marker, or partially formed Ruby would
turn a compiler gap into an application behavior change and is not an
acceptable compatibility strategy.

## Typed Expression Ownership

`RubyCompiler.compileExpr` exhaustively owns Haxe's `TypedExprDef` variants:

- Value-capable forms such as constants, fields, calls, functions, blocks,
  conditionals, switches, exceptions, construction, and enum access have
  explicit lowerings.
- `TVar`, `TFor`, `TWhile`, and `TReturn` are statement-only forms. They must be
  consumed by statement lowering; reaching value lowering is an internal
  correctness error.
- `TIdent` represents a compiler intrinsic or target-specific identifier. A
  supported intrinsic must be consumed by a named lowering before generic
  expression compilation. An unrecognized bare identifier fails with its typed
  expression kind, identifier, and Haxe source position.

The switch intentionally has no wildcard fallback. If Haxe adds another typed
expression variant, the compiler must make an explicit support decision rather
than inheriting a silent default.

## Structural Ruby Validation

Typed Haxe meaning lowers into structural `RubyAST` before target syntax is
printed. Ordinary migrated forms such as array access, expression
conditionals/blocks, statement sequences, enum members, `case`,
`begin/rescue`, and `raise` cannot fall back to raw strings or print a child
AST for re-embedding.

`RubyASTValidator` runs before file and standalone-expression printing. It
keeps declarations out of executable bodies, validates closed control shapes,
and cross-checks every typed hxruby runtime use. Child recursion and
declaration/executable body roles come from the exhaustive `RubyASTChildren`
schema, so validators and future generic analyses do not maintain independent
child switches. The checked source inventory and contributor rules are documented in
[Ruby AST And Semantic Lowering](ruby-ast-and-semantic-lowering.md).

Haxe catch arms are evaluated in source order. `haxe.Exception` is the Ruby
class `HxException`, so its subclasses are ordinary Ruby error classes that
are raised directly and rescued by class; other typed arms test the unwrapped
thrown value, which `HxValueException` carries when it is not an exception.
`Dynamic` is the value wildcard; exact `haxe.Exception` uses a typed runtime
adapter that retains a native Ruby exception for explicit rethrow. If no typed
arm matches, structural lowering emits bare Ruby `raise` instead of repairing
the result in the printer. This keeps the original exception identity and
backtrace. Haxe `TTry` does not carry cleanup, so the AST does not claim
`ensure` support without a producer.

## Intentional Erasure Is Different

Compiler-erased declarations and marker APIs remain explicit, documented
cases. Their lowering returns `RubyNoop` or another named representation before
general expression compilation. Likewise, conservative decoding of untyped
`@:value` metadata is a separate provenance boundary used by Haxe std fallbacks;
it does not authorize a fallback for typed application expressions.

Ruby AST declarations are also forbidden from reaching the inline-statement
renderer. Such a path is an internal compiler error because declarations need
file/class/module ownership and cannot be safely represented by an inline
comment or placeholder.

## Ruby Names Must Stay Distinct

Haxe names become Ruby names one at a time: `fooBar` becomes `foo_bar`, `_x`
becomes `x`, and type `Foo_Bar` becomes constant `FooBar` in `foo_bar.rb`. Two
Haxe names can thus get one Ruby name. Ruby keeps only the last definition of
a method and the compiler writes only the last file, so a collision that is
not found changes what the program computes. The compiler finds each
collision and either gives the names apart by a fixed rule or stops. Both
profiles use the same rules.

### Members

`reflaxe.ruby.naming.RubyMemberNames` gives a Ruby name to each member of a
compiled class. Extern classes are not changed.

| Case | Result |
| --- | --- |
| `@:native("name")` on the member | That name, as written. This is the way out of each rule below, with one limit: see "A static member named `new`" below. |
| The member implements an interface member, or overrides a parent member | The name the interface or the parent uses, so each typed call reaches one Ruby method. |
| The Ruby name is one that Ruby or `hxruby` calls on each object: `initialize`, `hash`, `send`, `method`, `inspect`, `to_s`, `freeze`, `dup`, `object_id`, `instance_variable_get`, and the others in `RESERVED_INSTANCE` | A trailing underscore is added (`hash_`). Ruby keywords already use this rule (`end_`). |
| A static member has the name of a method of each Ruby class object: `new`, `name`, `allocate`, `superclass`, `include`, `private`, `attr_accessor`, and the others in `RESERVED_STATIC` | A trailing underscore is added (`name_`). |
| Two members differ only in leading or trailing underscores (`_x` and `x`; `__format` and `format`) | Each keeps its Haxe underscores. A member that has no such neighbor keeps the short name (`_x` alone is `x`), so existing output does not change. |
| A member has the name of a property that has accessors and no storage (the backing field `_v` next to `var v(get, set)`) | The member keeps its Haxe underscores (`_v`). The property has no Ruby member; only `get_v` and `set_v` exist. If `_v` were the Ruby `v`, `Reflect.field(o, "v")` would read the backing field. A member of a parent class keeps the name it has when a child class adds the property. |
| Two members still have one name (`fooBar` and `foo_bar`; `getX` and the accessor `get_x`; `userId` and `userID`; `nil` and `nil_`) | Compile error. |

The error names both members and the Ruby name:

<!-- error: member-names-collide -->
```text
Main.hx:7: lines 7-9 : Static members `fooBar` and `foo_bar` of Labels both compile to the Ruby method name `foo_bar`. Rename one of them, or give one an explicit Ruby name with @:native("...").
```

A Haxe `toString` method is `to_string` in Ruby and is not affected. To define
Ruby's own `to_s`, `inspect`, or `hash` from Haxe, use `@:native("to_s")`.

A static member named `new` (`@:native("new")`) becomes the class method
`self.new`. Ruby creates an object through that method: the built-in one
allocates the object and calls `initialize`, the Haxe constructor, and a
subclass inherits it. So the compiler stops when the class or a parent class
has a constructor (at the member), or when a subclass declares one (at that
constructor): `new K(1)` would run the static member, and the constructor
would never run. A class without a constructor in its chain keeps `self.new`
as a factory. An `@:rubyExternStub` declaration names Ruby's own `new` and is
not affected.

A static method of a `@:rubyConcern` cannot have the Ruby name `new` either.
The concern emits its static methods in `class_methods`, and
ActiveSupport::Concern makes them class methods of each class that includes
the concern, so the method would replace `new` on all of those classes and
their constructors would never run. A static variable of a concern is a
variable of the module and may keep the name.

`@:rubyExtend(M)` emits `extend M`, which makes each instance member of the
module a class method of the class. So an instance method (or the reader of
an instance variable) of a compiled `@:rubyModule` or `@:rubyConcern` that has
the Ruby name `new` would replace `new` on the extending class too, also when
it comes from a module that `M` includes. The compiler stops at the
`@:rubyExtend` entry when the class or a parent has a constructor, or at the
constructor of the first subclass that declares one. The same module stays
valid with `@:rubyInclude`, where the member is an instance method, and with
`@:rubyExtend` on a class without a constructor, as a factory. An extern
module is Ruby's own module and is not checked: its `new` can call `super`.
`npm run test:ruby-name-collisions` checks these cases.

`Reflect` and `Dynamic` access convert a Haxe name to a Ruby name at run time.
A class with a member whose Ruby name is not that default lists it in
`self.__hx_ruby_names`, and `HXRuby.reflect_member_name` reads the list.
`Reflect.getProperty` and `Reflect.setProperty` make the accessor name of a
listed member from its Ruby name: for the field `_v` they look for `get__v`,
not for `get_v`, which is the getter of the property `v`. The differential
fixture `property_backing_field` checks these rules.

The list also holds a variable or a method with `@:native`, so reflection finds
it by its Haxe name and by its Ruby name, and `haxe.Json`, `haxe.Serializer`,
and `Reflect.copy` keep its value. `Reflect.fields` and
`Type.getInstanceFields` give the Haxe name. This is a difference from other
targets: the interpreter and Python know such a member by its native name only.
Two kinds are not in the list, and reflection does not find them by their Haxe
name: a method with a name that Ruby cannot give to a variable (`save!`,
`ready?`), and a variable or `dynamic` method that holds a function.
`test/fixtures/ruby_interop/native_member_reflection` checks these rules.

Haxe does not specify the order of `Reflect.fields`. For a structure, Ruby gives
the order in which the fields were set, as JavaScript does and as
`haxe.Json.stringify` writes them. `haxe.Serializer` writes the same order. The
interpreter gives another order. The names of a class or an instance come in
alphabetical order. Sort the list when the order matters.

A `static inline var` has no Ruby member, because the compiler writes its value
at each use. `Type.getClassFields` and `Reflect.fields` list it, as on other
targets, and `Reflect.field` reads its value from the `inline` part of
`self.__hx_fields`:

```ruby
def self.__hx_fields()
  {instance: [], static: ["LIMIT", "check"], inline: {"LIMIT" => 9}}
end
```

The differential fixture `static_inline_var_reflection` checks these rules.

### Types

Each Ruby file and each Ruby constant belongs to one Haxe type
(`RubyOutputLayout.claim`). Two types that map to one file or one constant
stop the compile:

<!-- error: type-names-collide -->
```text
Main.hx:16: lines 16-18 : Types `FooBar` and `Foo_Bar` both compile to the Ruby file `foo_bar.rb`. Rename one of them, or give one a different Ruby name with @:native("...").
```

Rails-native classes under `app/` (models, controllers, mailers, jobs,
channels) take their file and constant from the packages below the artifact
root: `controllers.admin.PostsController` is `Admin::PostsController` in
`app/controllers/admin/posts_controller.rb`. Packages above the root do not
namespace, so two classes can still map to one file. That stops the compile
too, and the message says to move one class to a sub-package of the root.

A type cannot take the file of something that the compiler writes itself, such
as `run.rb` or `hxruby/core.rb`, and two Rails artifacts cannot write one path.
Both stop the compile with `RHX2039` (see
[Two writers for one file](railshx-generated-artifact-ownership.md#two-writers-for-one-file)).

A type that has the name of a Ruby core or standard library constant gets a
trailing underscore (`Queue` becomes `Queue_`, `app.URI` becomes `App::URI_`).
At the root, the Haxe class would otherwise reopen the Ruby class. In a
package, it would hide the Ruby constant from the code the compiler emits in
that package (for example `URI.encode_www_form_component` for
`StringTools.urlEncode`). The list is `RubyNaming.RESERVED_CONSTANTS`.

A root type whose file would have the name of a standard library feature gets
an `hx_` prefix on the file (`Set` is written to `hx_set.rb`), because the
loader of default output puts the output directory first on `$LOAD_PATH` and
`require "set"` would load the generated file. A rooted output
(`-D reflaxe_ruby_namespace_root`) leaves the load path alone and keeps the
same file names.

Rails finds a class by its file name, and such a file name gives another
constant: Zeitwerk expects `Signal` in `signal.rb`, and `Set` is `Set_` in
`hx_set.rb`. No file name helps, because Zeitwerk reads `signal_.rb` as
`Signal` too, and file and constant names do not change in 1.x. So a Rails
build with such a type writes `config/initializers/railshx_constant_names.rb`.
It gives the main autoloader the constant of each such path, for example
`app/lib/railshx/generated/signal` with `Signal_`. The answer is for these paths only: your
own `app/models/billing/signal.rb` still defines `Billing::Signal`. The same
file covers acronyms (`HTTPClient` in `http_client.rb`), packages, private
types, models, controllers, and jobs. An application that replaces the
inflector must do that before this initializer runs.

- A model with a reserved name (`models.Process`, constant `Process_`) keeps
  the plain name for the keys that Rails derives: `params[:process]`,
  `processes_path`, and `process_id`.
- Rails cannot send a request to a controller in a package with a reserved
  name (`controllers.signal.ReportsController`): it makes the constant from
  the route, and `Signal` is a Ruby module. A typed route to it gets a warning.
- A root type and a package cannot share a path with two constants (`HTTP` and
  the package `http`). The build gives a warning.

A type in a package can have the path of a library file too: `net.Http` is
written to `net/http.rb`. Ruby code can require that path, so it does not
change in 1.x. For such a build the loader puts the output directory last on
`$LOAD_PATH`, with a comment that names the file. `require "net/http"` then
loads Ruby's library. To load the generated class by name, use the loader or
`require_relative`. `RubyOutputLayout.RUBY_LIBRARY_FILES` lists the files of
the standard library and the bundled gems. It does not list other gems.

A Haxe type can hide a root constant from the code around it. In a class of
package `app`, `Std` means `App::Std` when a type `app.Std` exists. A private
type of a module and an inherited nested type hide names in the same way.
`RubyConstantScope` finds such names from the types of the build and writes
the reference as `::Std` (`::MyLib::Std` in a rooted output). Every other
reference keeps its short form.

### Ruby Methods That The Compiler Calls

The compiler calls some `Kernel` methods without a receiver: `raise`, `puts`,
`print`, `exit`, and the `require_relative` of a nested type in a class body.
A Haxe member with such a name hides the Ruby method.
`RubyKernelCallLowering` then writes `Kernel.raise(...)`. A local named
`raise` hides only a `raise` without an argument, which becomes `raise()`. A
std `__ruby__` template marks such a call as `{Kernel#raise}`.

## Static Initialization Order

Haxe initializes the static variables of every class before `main`. A class
is initialized after the classes that its initializers use. Ruby runs a class
body when the file loads, so the order of `require` is the order of
initialization, and a constant that is not loaded yet raises `NameError`.

`reflaxe.ruby.compiler.RubyStaticInitOrder` reads the typed initializers and
keeps the Haxe order in pure Ruby output:

- **Load order.** The loader `hx_loader.rb` loads the class files in the
  order in which Haxe initializes the classes (modules sorted by path,
  dependencies first). Before a class with initializers, it loads every class
  that those initializers can run code of.
- **Class body needs.** A superclass, an interface, and a Haxe-authored
  module named by `@:rubyInclude`, `@:rubyPrepend`, or `@:rubyExtend` load
  before the class that names them. The file of a private type is nested
  under its module's class (`owner/helper.rb` reopens `class Owner`), so the
  owner file loads first; otherwise Ruby raises "superclass mismatch". A
  private interface or mixin of a class with a superclass is needed at the
  `include` line, so the class body requires it in its first lines.
- **Private base class.** `class Dog extends Animal`, with a private `Animal`
  in the same module, cannot use the nested name: Ruby needs the superclass
  before it can create `Dog`, and `Dog::Animal` needs `Dog`. All private types
  of such a module go to a module beside the class: `DogPrivate::Animal` in
  `dog_private/animal.rb`. If a type `DogPrivate` exists, the name is
  `DogPrivatePrivate`. Reflection still gives the Haxe name `_Dog.Animal`.
  Every other private type keeps its nested name and file. `RubyModuleNesting`
  makes this decision, for pure Ruby and for Rails output.
- **`__init__`.** The code of `static function __init__` runs once, after the
  static variables of its own class and before those of the next class, as in
  the Haxe interpreter. It is written to `def self.__hx_class_init`, which the
  class body calls in its last line. The classes that it uses count for the
  load order and for cycles. An extern class has no generated Ruby class, so
  its `__init__` gets a compile warning and does not run.
- **Overrides and interfaces.** An initializer can call a method through an
  interface or a base class. The search for the load order does not follow the
  override, because that would change the order of programs that work. If the
  override names a class that loads later, the loader registers that class
  with Ruby's `autoload` just before the initializer, and Ruby loads it on
  first use.
- **Requires.** A class file requires the classes and enums that its
  initializer expressions name. The names come from the typed expression. A
  file is required only if the build emitted it.
- **Own class.** If an initializer calls the constructor or a method of its
  own class, the assignments move below the methods, with a comment.
- **Cycles.** If two classes need each other while they load (`A.x = B.y + 1`
  with `B.y = A.k`, or a base class that creates its subclass), no load order
  is correct. The initializers of those classes, and of each class that uses
  them, move into `def self.__hx_static_init`. The loader calls that method
  at the position of the class in the Haxe order. The method has a comment
  that gives the cause. All other classes keep plain class-level assignments.
- **Rails output.** The generated initializer `railshx_haxe_std.rb` loads the
  std files in the order of their paths, before the application code. The same
  search for cycles runs on the std classes. Such a class, for example
  `haxe.Unserializer`, gets `__hx_static_init`, and the initializer (and
  `run.rb`) calls it after the last std file. Application classes load through
  Zeitwerk, which finds their order itself.

Entry files of pure Ruby output:

- **`hx_loader.rb`** is written by every build, with or without `-main`. It
  requires every emitted file in Haxe initialization order and calls the
  deferred initializers. A library build is used with
  `require "<out>/hx_loader"`. Ruby loads a required file once, so each
  initializer runs once.
- **`run.rb`** is written when `Main.main` exists. It requires the loader and
  calls `Main.main`. `ruby <out>/run.rb` starts a program as before.
- **`main.rb`** starts with a guard: run as a script (`ruby <out>/main.rb`),
  it requires `run.rb` and stops. `run.rb` then loads `main.rb` in its Haxe
  position as a required file, so the class body runs once. The guard is
  `__FILE__ == $PROGRAM_NAME && caller.empty?`. The second test is false in
  that nested load, also when the script was started with an absolute path.
  Required from other Ruby code, `main.rb` only defines `Main`.
- **A class file with deferred initializers** ends with a
  `require_relative` of the loader. If Ruby code requires such a file
  directly, the file loads the loader, which calls the initializers. Two
  guards prevent a circular require, and both use file paths of this output
  only. The class file skips the require when the loader of its output is on
  the call stack. The loader skips the file of a deferred class when Ruby is
  requiring that file at that moment (the loader keeps those paths in the
  local variable `loading`). A class file whose superclass (or another type
  above its class line) is deferred hands over in its first lines instead, if
  the loader needs that class: it requires the loader and returns, and the
  loader runs the file with `load` at its position. No global variable or constant is involved, so
  two compiled outputs in one Ruby process do not change each other's load
  order. What two outputs share is in
  [Two Outputs In One Process](getting-started.md#two-outputs-in-one-process).
  A program without deferred initializers has none of these lines.
- **Another class file on its own** is not an entry file. It requires the types
  that its class body needs, not the types that only its method bodies use. A
  later call, or a static initializer that makes such a call, can then raise
  `uninitialized constant`. Require `hx_loader.rb`, which loads every file.
- **Reserved names.** A Haxe type cannot compile to `hx_loader.rb`, or to
  `run.rb` in a build with `Main.main`. The compile stops and names the type
  (for example a root class `HxLoader` or `Run`). Rename the type or use
  `@:native`. Before this check, `run.rb` silently replaced the file of a
  root type `Run`.

Limits:

- The dependency search also follows instance methods, because Ruby must load
  a constant before code can name it. Haxe does not follow them. A program
  that reads a static variable through an instance method before Haxe
  initialized it gets `null` from Haxe and the initialized value here. The
  same is true for a class that `autoload` loads. A program that works keeps
  its load order in 1.x (differential fixture `static_init_dispatch_statics`).
- The loader is the supported way to load the output. One class file
  requires only its superclass, its interfaces, its mixin modules, and the
  types that its inline initializers name. It does not require the types
  that its methods use.
- A private enum of the module of a class is written to a nested file
  (`machine/state.rb`) that reopens the class. When the static initializers
  of the class use that enum, the class body requires the file in its first
  lines, after the class line has declared the superclass. A require above
  the class would raise "superclass mismatch".
- The file of a nested private type (`owner/helper.rb`) is not a file to load
  first. If the owner has a superclass, a later load of the owner raises
  "superclass mismatch". Require the owner file or the loader.
- After a direct load of a deferred class file, `ruby -w` can print "circular
  require considered harmful" when a subclass file requires that file again.
  The class is already defined at that point, so the warning has no effect.
- Rails output has no loader and defers nothing: Zeitwerk owns the load
  order there. It keeps its earlier `run.rb` and `main.rb`.
  - An application class requires its superclass, its interfaces, and every
    emitted class that its static initializers can run. A private class of its
    own module is required in the class body. The requires use the
    real output paths and never name a file that the build did not write.
    They never name a Rails-native artifact (`app/models/todo.rb`): Zeitwerk
    autoloads those.
  - An initializer that calls a method of its own class is written below
    the methods. This also applies to controllers, mailers, jobs, channels,
    and cable connections.
  - A static initializer of a plain class that reaches a subclass of that
    class is a compile error at the static variable. Example:
    `Shape.fallback = new Circle()` where `Circle` extends `Shape`. When
    Rails loads `Circle` first, the body of `Shape` runs before `Circle`
    exists. Compute such a value on first use, in a static function that
    caches its result.
  - Two plain classes whose static initializers always use each other
    (`Left.total = Right.seed + 1` and `Right.copy = Left.base`) get a
    warning, because no load order works: the first use of either class raises
    `NameError`, and so does eager loading in production. The warning names
    each step of the cycle. `-D reflaxe_ruby_strict_rails_load_cycles` makes
    it an error. A cycle through a branch, a loop, a `try`, or the body of a function
    can work in some load orders, so it is not reported.
  - `__init__` runs in the last line of the class body. Classes that only
    `__init__` uses are required just above that line. The code is left out,
    with a warning, when a class that it uses needs this class loaded first (a
    subclass, for example): Rails can load that class first, and the code
    would stop it from loading.
  - Not checked: static initializers of a Rails artifact class (a controller,
    a job) that use a subclass or each other.
  - `ruby run.rb` has no autoloader. A class that is reached only through an
    override or an interface is not registered there, as it is in
    `hx_loader.rb`. In a Rails application Zeitwerk loads it.
  - A compiled std type keeps the earlier untyped requires.

  `npm run test:rails-autoload` covers these rules: it runs `run.rb`, loads
  the output with a Zeitwerk loader in every first-load order, and compiles
  the fixtures `invalid_static_cycle` and `certain_static_cycle` in
  `test/fixtures/rails_autoload`. It also loads every reserved name through
  the generated name initializer, and with `REQUIRE_RAILS=1` it boots
  `test/fixtures/rails_constant_names` in a Rails application.

The differential fixture `area_static_init` and the snapshot case
`static_init_order` use one program for these cases. `npm run
test:ruby-loader` (`scripts/ci/ruby-loader-smoke.js`) compiles a library
without `-main` and a program, both with a static cycle. It compares the
loader, `run.rb`, `main.rb`, and a direct require of a deferred class file
with the Haxe interpreter. It loads two separately compiled libraries into one
Ruby process in both orders, runs a program whose `Main` has deferred
initializers, and proves that the reserved file names stop the compile.
The fixture `private_type_loading` has the private types: owners with a
superclass, private base classes, and owners that are not a class. The loader
lane requires each of its class files first, and `npm run test:rails-autoload`
loads its Rails output.

`npm run test:ruby-namespace-root` (`scripts/ci/ruby-namespace-root-smoke.js`)
owns the opt-in output namespace
([Output Namespace](getting-started.md#output-namespace)). It compiles one
program four ways (default, `reflaxe_ruby_namespace_root`,
`reflaxe_ruby_prune_type_shells`, and both) and compares each with the Haxe
interpreter. It proves that a rooted output defines one top-level constant
and loads without a Ruby warning, that two outputs with different roots share
no runtime, that pruning writes only the type shells that the program names,
and that an invalid root stops the compile. The differential lane takes the
same defines: `npm run test:differential -- -D reflaxe_ruby_namespace_root=Hx
-D reflaxe_ruby_prune_type_shells`.

The opt-in protected accessors of private variables
([Private Variables](getting-started.md#private-variables)) have the
differential fixture `private_field_access` and the snapshot case
`private_field_accessors`, which compile one program. The program reads and
writes private variables from each place that Haxe allows: the object, another
instance, a subclass, a static method, `@:access`, `@:privateAccess`, an
expanded `inline` method, a closure, and reflection. Run the lane with and
without the define:
`npm run test:differential -- -D reflaxe_ruby_private_field_accessors`.
The opt-in protected methods
([Private Methods](getting-started.md#private-methods)) have the fixture
`private_method_access` and the snapshot case `private_members`. That program
calls private methods and property accessors, and writes a `(default, null)`
variable, from the same places, from a closure, from the base class on a
subclass's private override, and through reflection:
`npm run test:differential -- -D reflaxe_ruby_private_members`.

The opt-in reflection metadata pruning
([Reflection Metadata](getting-started.md#reflection-metadata)) has the
differential fixture `reflection_metadata_unused` and two snapshot cases:
`reflection_metadata_pruned` compiles that fixture, which needs no metadata,
and shows every class without `__hx_name` and `__hx_fields`;
`reflection_metadata_kept` compiles `anon_to_string`, which passes a
`Dynamic` value to `Std.string`, and shows the metadata kept. The analysis
(`RubyReflectionReach`) judges the typed tree, so `npm run
test:runtime-usage` checks its two assumptions about the runtime: each
helper that it lets raw Ruby code name never reads the metadata in
`runtime/hxruby/core.rb`, and the compiler emits the helpers that do read it
only in the places that the analysis knows. Run the lane with the define:
`npm run test:differential -- -D reflaxe_ruby_prune_reflection_metadata`.

The opt-in String-key structure fields
([Fields Of A Structure](profiles.md#fields-of-a-structure)) have the
differential fixture `typedef_field_reads`, which matches the interpreter
with and without the define, and two snapshot cases of it:
`typedef_field_reads` shows every structure field through the hxruby helpers,
and `typedef_field_reads_string_keys` shows the Hash index for the structures
that only an object literal can make. `npm run test:ruby-interop` runs
`test/fixtures/ruby_interop/structure_keys` in both modes: a Ruby caller's
Symbol-key Hash reads by default and reads as absent with the define. Run the
lane with the define:
`npm run test:differential -- -D reflaxe_ruby_string_key_structures`.

## Executable Gate

Run:

```bash
npm run test:ruby-unsupported-expressions
npm run test:ruby-name-collisions
npm run test:ruby-ast
npm run test:ruby-ast-inventory
npm run test:exception-flow
```

The positive fixture proves variable declarations, loops, `continue`, `break`,
and `return` remain in statement lowering and execute correctly. The negative
fixture deliberately retains Haxe's `__unprotect__` compiler intrinsic so a
bare `TIdent` reaches the boundary; compilation must fail with an actionable,
source-positioned diagnostic. The intrinsic is confined to that negative test
and is not an application-facing escape hatch.

`test:ruby-name-collisions` compiles each colliding pair under both profiles
and requires the error text above. It also compiles the cases the rules
resolve and requires the Ruby names in the table. The differential fixtures
`names_*` and `area_names_members` check the values those programs compute.
