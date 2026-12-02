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
| `@:native("name")` on the member | That name, as written. This is the way out of each rule below. |
| The member implements an interface member, or overrides a parent member | The name the interface or the parent uses, so each typed call reaches one Ruby method. |
| The Ruby name is one that Ruby or `hxruby` calls on each object: `initialize`, `hash`, `send`, `method`, `inspect`, `to_s`, `freeze`, `dup`, `object_id`, `instance_variable_get`, and the others in `RESERVED_INSTANCE` | A trailing underscore is added (`hash_`). Ruby keywords already use this rule (`end_`). |
| A static member has the name of a method of each Ruby class object: `new`, `name`, `allocate`, `superclass`, `include`, `private`, `attr_accessor`, and the others in `RESERVED_STATIC` | A trailing underscore is added (`name_`). |
| Two members differ only in leading or trailing underscores (`_x` and `x`; `__format` and `format`) | Each keeps its Haxe underscores. A member that has no such neighbor keeps the short name (`_x` alone is `x`), so existing output does not change. |
| Two members still have one name (`fooBar` and `foo_bar`; `getX` and the accessor `get_x`; `userId` and `userID`; `nil` and `nil_`) | Compile error. |

The error names both members and the Ruby name:

```text
Main.hx:3: characters 3-26 : Members `fooBar` and `foo_bar` of CC both compile to the Ruby method name `foo_bar`. Rename one of them, or give one an explicit Ruby name with @:native("...").
```

A Haxe `toString` method is `to_string` in Ruby and is not affected. To define
Ruby's own `to_s`, `inspect`, or `hash` from Haxe, use `@:native("to_s")`.

`Reflect` and `Dynamic` access convert a Haxe name to a Ruby name at run time.
A class with a member whose Ruby name is not that default lists it in
`self.__hx_ruby_names`, and `HXRuby.reflect_member_name` reads the list.

### Types

Each Ruby file and each Ruby constant belongs to one Haxe type
(`RubyOutputLayout.claim`). Two types that map to one file or one constant
stop the compile:

```text
Main.hx:4: lines 4-6 : Types `Foo_Bar` and `FooBar` both compile to the Ruby file `foo_bar.rb`. Rename one of them, or give one a different Ruby name with @:native("...").
```

Rails-native classes under `app/` (models, controllers, mailers, jobs,
channels) take their file and constant from the packages below the artifact
root: `controllers.admin.PostsController` is `Admin::PostsController` in
`app/controllers/admin/posts_controller.rb`. Packages above the root do not
namespace, so two classes can still map to one file. That stops the compile
too, and the message says to move one class to a sub-package of the root.

A type that has the name of a Ruby core or standard library constant gets a
trailing underscore (`Queue` becomes `Queue_`, `app.URI` becomes `App::URI_`).
At the root, the Haxe class would otherwise reopen the Ruby class. In a
package, it would hide the Ruby constant from the code the compiler emits in
that package (for example `URI.encode_www_form_component` for
`StringTools.urlEncode`). The list is `RubyNaming.RESERVED_CONSTANTS`.

A root type whose file would have the name of a standard library feature gets
an `hx_` prefix on the file (`Set` is written to `hx_set.rb`), because the
output directory is first on `$LOAD_PATH` and `require "set"` would load the
generated file.

## Static Initialization Order

Haxe initializes the static variables of every class before `main`. A class
is initialized after the classes that its initializers use. Ruby runs a class
body when the file loads, so the order of `require` is the order of
initialization, and a constant that is not loaded yet raises `NameError`.

`reflaxe.ruby.compiler.RubyStaticInitOrder` reads the typed initializers and
keeps the Haxe order in pure Ruby output:

- **Load order.** `run.rb` loads the class files in the order in which Haxe
  initializes the classes (modules sorted by path, dependencies first). Before
  a class with initializers, it loads every class that those initializers can
  run code of.
- **Class body needs.** A superclass, an interface, and a Haxe-authored
  module named by `@:rubyInclude`, `@:rubyPrepend`, or `@:rubyExtend` load
  before the class that names them. The file of a private type is nested
  under its module's class (`owner/helper.rb` reopens `class Owner`), so the
  owner file loads first; otherwise Ruby raises "superclass mismatch".
- **Requires.** A class file requires the classes and enums that its
  initializer expressions name. The names come from the typed expression. A
  file is required only if the build emitted it.
- **Own class.** If an initializer calls the constructor or a method of its
  own class, the assignments move below the methods, with a comment.
- **Cycles.** If two classes need each other while they load (`A.x = B.y + 1`
  with `B.y = A.k`, or a base class that creates its subclass), no load order
  is correct. The initializers of those classes, and of each class that uses
  them, move into `def self.__hx_static_init`. `run.rb` calls that method at
  the position of the class in the Haxe order. The method has a comment that
  gives the cause. All other classes keep plain class-level assignments.

Limits:

- The dependency search also follows instance methods, because Ruby must load
  a constant before code can name it. Haxe does not follow them. A program
  that reads a static variable through an instance method before Haxe
  initialized it gets `null` from Haxe and the initialized value here.
- A method that is reached only through an override or an interface is not
  followed.
- Without `Main.main` no `run.rb` is written, so nothing is deferred: a cycle
  still fails when a file loads. A file with deferred initializers that is
  loaded without `run.rb` leaves those static variables `nil`.
- Rails output keeps its earlier requires and defers nothing: Zeitwerk owns
  the load order there.

The differential fixture `area_static_init` and the snapshot case
`static_init_order` use one program for these cases.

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
