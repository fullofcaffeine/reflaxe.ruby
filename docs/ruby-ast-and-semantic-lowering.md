# Ruby AST And Semantic Lowering

RubyHx keeps one compiler pipeline:

```text
Haxe TypedExpr -> focused Ruby semantic plans -> RubyAST -> RubyASTPrinter -> .rb
```

This is the implemented architecture contract for
[GitHub issue #20](https://github.com/fullofcaffeine/reflaxe.ruby/issues/20).
The issue was sound and worth implementing in a bounded form. RubyHx already
had a target AST, so a universal IR or a duplicate Haxe AST would have added
cost without a new correctness boundary. The real gap was that ordinary Ruby
syntax and several observable Ruby-specific decisions became text or ambient
state too early.

## Live Assessment

At this slice:

- `RubyCompiler.hx` is 10,833 lines and remains the Reflaxe orchestration
  entrypoint.
- `RubyAST.hx` is 133 lines and owns closed expression/statement syntax.
- `RubyExceptionLowering.hx` is 133 lines and owns pre-filter typed catch
  dispatch through structural RubyAST plus an exact core-runtime-use count.
- `RubyInt32Lowering.hx` is 46 lines and owns signed 32-bit clamping plus
  five-bit signed/unsigned shift shaping through ordinary structural RubyAST.
- `RubyLoopLowering.hx` owns the fixed structural iterator/`while` expansion
  without retaining a semantic loop node or depending back on the compiler.
- `RubyArrayLoopLowering.hx` owns the Ruby block form of a Haxe loop over an
  Array or over a `@:rubyEnumerable` extern: `array.each do |x| ... end`, and
  `array.map { |x| value }` for a loop that only collects one value for each
  element.
- `RubyStringLoopLowering.hx` owns the Ruby block form of a Haxe loop that
  reads a String one character at a time: `text.each_char do |char| ... end`
  for `for (i in 0...text.length)` with `text.charAt(i)` or
  `text.charCodeAt(i)` reads.
- `RubyValueTailLowering.hx` owns the value of a used block, `switch` arm, or
  `try`/`catch` body that ends in a postfix `++`/`--`: it lowers that step in
  value position, so the body yields the value from before the update.
- `RubyIdentityCarrier.hx` recognizes the blocks that an inline abstract
  conversion leaves in the typed AST (`{ var v = value; var this1; this1 = v;
  this1; }` and its nested and cast forms) and returns the carried value, so
  `render(locals: {...})` and other abstract-typed keyword values stay Ruby
  literals, and any such block in value position prints as its value
  (`file_path("docs/readme")`, not a `begin this1 = nil ... end` block).
  Its `statements` gives the same result for the statements of a block that
  is lowered as a statement, a `switch` arm, an `if` branch, or a `try` body,
  and also removes the box at the end of a constructor that computes its
  value or runs code first (`{ var v = value; var this1; this1 = v + v;
  this1; }` lowers to `v + v`). `RubyValueTailLowering` reads the tail of a
  block through the same function, so a push or postfix step that a box held
  keeps its value form. The `abstract_constructor_carriers` differential
  fixture and snapshot own this behaviour. `statements` also puts the
  receiver of an inline abstract method back in place of its box
  (`{ var this1 = list(); this1.length; }` lowers to `list().length`) when
  the receiver still runs once and at the same point: the box is read once,
  outside any loop or function, and every step before that read is one the
  receiver cannot affect or be affected by. Arguments that the method binds
  after the receiver move into their reads first, so `a() + b()` keeps its
  order. A method that reads `this` twice or after other code keeps the box.
  The `abstract_method_receivers` differential fixture and snapshot own this
  behaviour.
- `RubyLocalDeclarations.hx` finds a local declared without a value whose
  first later mention in the same block is a plain assignment
  (`var a; a = x;`), so the declaration prints no `a = nil` line.
- `RubySpecialCalls.hx` owns the dispatch of special calls (`Std.string(x)`,
  `s.substr(1)`, `relation.where({...})`, `__ruby__(...)`): a table keyed by
  the callee's owner path and field name decides which matchers a call
  reaches, in the order of the former matcher chain. It also owns the core
  `Std`, `Reflect`, `Sys`, `StringTools`, `String`, and `Array` call
  lowerings. The RailsHx matchers stay in `RubyCompiler` and are passed in as
  function values. A matcher lowers a subtree only after it has decided to
  claim the call.
- `RubySwitchLowering.hx` owns the `RubyCase` for a typed `switch`. A `switch`
  that compares class or enum type values becomes a `case` without a subject
  and with `subject == Type` conditions, because Ruby `when Type` tests
  instance-of and not the type itself. An enum `switch` keeps the integer
  dispatch `case value.__hx_index` / `when 0`: Ruby jumps to an integer `when`
  in one step, and a null subject still fails, where a `when` per constructor
  class would test each class in turn and send null to the `else` branch.
- `RubyPatternBindings.hx` names the locals that hold the parts a `switch`
  matches: enum constructor arguments, array elements, and structure fields.
  Haxe's pattern matcher reads each part into a temporary and copies it into
  the pattern variable (`var _g = s.radius; var radius = _g;`, `var _g =
  pair[0]; var a = _g;`). The temporary takes the pattern variable's Ruby
  local when both hold the same value wherever either is read, so the arm
  reads `radius = s.radius` or `a = pair[0]`, and a read that nothing uses
  and that has no effect is left out. Only names change; the typed AST and
  the order of evaluation stay as Haxe typed them. The
  `enum_switch_bindings` and `array_struct_pattern_bindings` differential
  fixtures own this behaviour, and the `array_struct_pattern_bindings`
  snapshot owns the array and structure shapes.
- `RubyReferenceLowering.hx` is an 85-line, one-way service for already-resolved
  Ruby constant paths, members, method references, and the few compiler-owned
  static-value recipes that share those forms.
- `RailsStaticReferenceLowering.hx` separately owns the Rails MIME and request
  variant token mappings as structural RubyAST.
- `RubyASTChildren` exhaustively owns every immediate structural child and the
  declaration-versus-executable role of every statement body, in a rebuilding
  form for transforms and a read-only form for walks.
- `RubyASTValidator` checks cross-node invariants in one read-only pass for
  each printed file, before the file's text exists (see
  [Validation Once Per File](#validation-once-per-file)).
- `RubyCallablePlan` records definition-side block and keyword decisions once
  per method.
- `RailsCallArgumentPlan` records the narrow status/locals source facts shared
  by structural callable calls and remaining validated Rails text boundaries.
- `RubyRuntimePlan` closes the 50 compiler-selected hxruby helpers and gives
  each emitted use a semantic intent.
- The checked inventory currently classifies 206 raw or print-reembed source
  sites: 85 print-reembed, 87 validated-framework, 14 compatibility-boundary,
  10 AST-infrastructure, 5 explicit raw, 3 core-lowering, 1
  target-declaration, and the one final output boundary. It held 265 before
  the declaration nodes of `haxe_ruby-0yfx.2` and 208 before the
  `class_methods` block and the dynamic-method accessors of
  `haxe_ruby-0yfx.8`. The count is planning evidence, not a product-quality
  score.

The root compiler ceiling moved down with the extraction. The narrow Rails
call-argument plan follows the same one-way service boundary; broader
Rails-specific extraction remains governed separately by
[Ruby Compiler Rails Module Extraction](ruby-compiler-rails-module-extraction.md);
it was intentionally not folded into this core AST slice.

## Layer Ownership

| Layer | Owns | Must not own |
| --- | --- | --- |
| Haxe `TypedExpr` | Resolved Haxe meaning, types, declarations, and source positions | Ruby punctuation |
| Focused semantic plans | Observable Ruby choices that need independent validation | A second copy of every `TypedExprDef` |
| Focused vertical lowerings | One source/target semantic gap through structural AST plus explicit runtime requirements | Global compiler state or printer-side repair |
| `RubyAST` | Ruby declarations, expressions, statements, control flow, calls, and runtime-use nodes | Haxe type analysis or target text |
| `RubyASTChildren` | Exhaustive immediate children, deterministic child order, and declaration/executable body roles | Semantic lowering, raw-text inspection, or pass scheduling |
| `RubyASTValidator` | Cross-node shape, executable/declaration contexts, and plan/use agreement | Syntax formatting |
| `RubyASTPrinter` | Tokens, precedence, escaping, indentation, and line endings | Semantic rediscovery |
| `RubyOutputIterator` | The single final AST-to-file print boundary | Compiler-side print/re-embedding |

## Structural Syntax Contract

Ordinary migrated syntax is structural:

- `TArray` uses `RubyIndex` in value and assignment positions.
- expression `TIf` uses `RubyConditional`;
- expression `TBlock` uses `RubyBegin`;
- statement `TBlock` uses `RubyStatementSequence`;
- `RubyLocated` holds the Haxe position of one statement for the source map
  (`RubySourceMap`). It prints as the statement alone and exists only while a
  compile writes a map, so a pattern match on a lowered statement must accept it;
- enum tag/parameter access uses `RubyMember`;
- resolved Ruby constants and type owners use the validated `RubyConstantPath`
  leaf, while ordinary instance/static reads and assignment places use
  `RubyMember`;
- statement and expression `TSwitch` use `RubyCase` with structural arms and
  an optional default body; its scrutinee is absent when each arm holds its
  own `subject == Type` condition;
- statement and expression `TTry` use `RubyBeginRescue`;
- statement and expression `TThrow` use `RubyRaise`;
- statement and expression `TBreak`/`TContinue` use payload-free `RubyBreak`
  and `RubyNext`; and
- residual `TFor` uses structural assignment, calls, and `RubyWhileStmt`;
- `do { } while (cond)` uses `RubyDoWhileStmt` (`begin ... end while cond`), so
  the body runs before the first test and `next` still re-evaluates the
  condition;
- a loop whose pass locals are captured by a closure uses a native block call
  (`0.step do ... end`) with `RubyBreakUnless` (`break unless cond`) as its
  test, so each pass has its own Ruby variables;
- `haxe.Int32` casts, arithmetic result clamps, and signed/unsigned shifts use
  nested `RubyBinary`/`RubyCall` expressions rather than rendered fragments;
  and
- class-level declarations use declaration nodes, and the printer owns their
  punctuation: `RubySingletonClassDecl` (`class << self`),
  `RubySingletonMethodDecl` (`def self.name(args)`, also every static method,
  the enum constructor factories, and the `__hx_name`, `__hx_fields`,
  `__hx_ruby_names`, and `__hx_constructs` reflection methods),
  `RubyAttributeDecl` (`attr_accessor :name`, `attr_reader`, `attr_writer`,
  with a `protected ` prefix), `RubyVisibilityDecl` (`protected :name`),
  `RubyModuleMixinDecl` (`include`, `prepend`, `extend`), and
  `RubyRequireDecl` (`require "x"`, `require_relative "x"`); a static
  variable is a `RubyInstanceVariable` (`@name`) assigned in the class body
  or in the deferred initializer;
- a `@:rubyConcern` writes its static methods in a `RubyDeclarationBlock`
  (`class_methods do ... end`), a call whose block body has the declaration
  role, so the validator checks the methods in it as class-body declarations;
- a Haxe `dynamic function` has two structural accessors, which
  `RubyDynamicMethods` builds: a reader that starts with `RubyReturnIf`
  (`return @__hx_dynamic_x if instance_variable_defined?(:@__hx_dynamic_x)`),
  and a writer whose `RubyDefineSingletonMethod` prints
  `define_singleton_method(:x) do |*args| ... end`. That node takes method
  parameters, which a `RubyBlock` cannot express (`*args`), and prints its
  method body in `do ... end` form even when the body is one line. The printer
  writes the name of an instance or class variable as a bare symbol
  (`:@name`, `:@@name`), as `RubySymbolLiteral` does for text;
- ActiveStorage attachables (`{"io" => ..., "filename" => ...}`, arrays of
  attachables) and ActionMailer attachment values (`{content: ..., mime_type:
  ...}`) are ordinary `RubyHash`, `RubySymbolHash`, and `RubyArray` nodes, and
  the attachment writer is a `[]=` `RubyCall`, printed as
  `attachments["name"] = value` in statement position and in parentheses as a
  value, like a `name=` writer call;
- `ruby.Symbol.of` (also the implicit String to Symbol conversion, which is the
  same `@:from` call), `ruby.Symbol.toString` (`RubyCall` to `to_s`, also the
  implicit Symbol to String conversion), canonical Rails `PermitSpec.field`, and literal-key
  `PermitSpec.nested` use `RubySymbol`, `RubyCall`, and `RubySymbolHash` rather
  than rendered symbol/hash fragments; and
- Ruby callable receivers, positional values, literal keyword values, splats,
  block passes, and plain method values use `RubyCallableCall`,
  `RubyCallArgument`, `RubyCall`, and `RubySymbol` without rendering a child
  expression and re-embedding it as raw Ruby; and
- array key/value iterator function values use a structural zero-argument
  `RubyLambda` rather than a raw arrow-function fragment; and
- optional and default arguments use `RubyOptionalParameter` on methods and on
  `RubyCallableLambda` function values, plus one `RubyAssignIfNil` entry
  statement (`name = default if name.nil?`) for each non-null default.
  `RubyDefaultArguments` owns this shape, because Haxe applies a default to a
  received `null` and Ruby applies one only to an omitted argument. A Rails
  scope has the same shape. A native Ruby block gets the entry statement only:
  Ruby passes nil for an argument that `yield` leaves out.

These paths do not print a child AST and insert the resulting string into a raw
node. The switch migration preserves the existing Ruby runtime behavior and
the committed `switch_cases` snapshot byte for byte.

Exception lowering is a bounded semantic migration because Reflaxe captures
the typed tree before Haxe target exception filtering. `haxe.Exception` is the
runtime class `HxException`, an ordinary `StandardError`: the Haxe typer loads
its own `haxe.Exception` extern before the Ruby std classpath exists, so
`RubyExceptionLowering.bridgeStdException` gives that extern the `@:native`
name instead of a staged std file. A class that extends `haxe.Exception`
emits `class MyError < HxException`, `throw new MyError(...)` emits
`raise MyError.new(...)`, and a leading run of catch arms for such classes
emits native `rescue MyError => error` clauses, which Ruby tries in source
order.

The first catch arm that Ruby cannot test by class starts one structural
`rescue StandardError` clause. An arm whose extern extends `ruby.Exception` and
not `ruby.StandardError` adds its class to that clause; a wildcard does not
(docs/profiles.md, "Ruby Exceptions In A Haxe Catch"). It dispatches the
remaining arms in source order: a `haxe.Exception` subclass with `is_a?` on the raised object, every
other type with a typed `HXRuby.is_of_type` check on the thrown value. A
thrown value that is not an exception travels in `HxValueException`
(`haxe.ValueException`), and only arms that read that value unwrap it.
`Dynamic` receives the unwrapped thrown value. The exact `haxe.Exception`
wildcard receives an `HxException.caught` adapter so its typed message
accessor works for native Ruby errors; an explicit throw of that adapter
restores the original native exception. A nonmatching arm emits a bare
`raise`, preserving Ruby identity and backtrace, and `HxException.wrap`
evaluates the thrown expression once.

Two limits are deliberate. `haxe.Exception.stack` is an empty `CallStack`:
`haxe.CallStack.exceptionStack()` gives the frames of a Ruby backtrace, but the
exception object does not keep them, so `details()` lists messages without
frames. A `ValueException` that the program constructs and
throws itself reaches `catch (e:Dynamic)` as its value, as on the JavaScript
target; the Haxe interpreter binds the carrier there.

This slice deliberately has no `ensure` field or general control-flow IR:
Haxe `TTry` has no cleanup payload, so no current producer or independent
consumer earns that representation.

Haxe 4.3 normalizes many authored `for` loops to `TWhile` before Reflaxe sees
them, but `TFor` remains part of the typed input contract for explicitly
assembled or otherwise unnormalized trees. `RubyLoopLowering` owns that
residual path as ordinary target structure: the caller selects and compiles the
iterator expression once, allocates its readable source-position temporary in
the request-local collision domain, and supplies the compiled body. The focused
contract pre-reserves that exact temporary and proves deterministic suffixing,
while runtime evidence covers one-time iterable evaluation and nested
`break`/`continue` behavior. A `LoopPlan` would retain no additional fact and
therefore does not pass the semantic-plan admission test.

A Haxe loop body is a scope: a local declared in it, the `for` variable
included, is a new variable in every pass. A Ruby `while` has no scope, so a
closure made in one pass would share its locals with every other pass and see
their last values. `RubyBlockSemantics.loopPassCaptures` therefore names the
pass locals that a nested function reads or writes, and `RubyLoopLowering`
changes only those loops to a block:

```ruby
# Block loop, not `while`: a closure captures `value`, so each pass needs its own.
0.step do
  break unless (index < values.length)
  value = values[index]
  index = (index + 1)
  makers.push(->() { value })
end
```

A local first assigned in a Ruby block is new on each call of the block, and
the compiler gives each Haxe local of a method a different Ruby name, so the
pass locals cannot be variables of the enclosing method. `break` and `next`
keep their loop meaning in a block, and `return` leaves the enclosing method
or lambda. `Kernel#loop` is not used: it rescues `StopIteration`, which a
`while` lets through. A post-test loop takes the pass number as the block
parameter and skips the test in pass zero only, so `next` still reaches the
test. The analysis does not try to prove that a closure stays inside its pass;
a loop with no capture keeps the plain `while`, and the generated comment names
the captured locals because the block form is visible scaffolding. The
`loop_closure_capture` differential fixture and the `core_semantics`
`LoopCaptureCases` snapshot own this contract.

A loop over an Array does not reach that path. Haxe rewrites `for (x in array)`,
an array comprehension, and the inline `Array.map` and `Array.filter` to a
counter loop: `var _g = 0; var _g1 = array; while (_g < _g1.length) { var x =
_g1[_g]; ++_g; ... }`. `RubyArrayLoopLowering` recognises exactly that typed
shape and emits the Ruby a person writes:

```ruby
values.each do |value|
  total = (total + value)
end
users = User.order(name: :asc).to_a().map { |user| (user.id == rejected.id) ? rejected : user }
```

The block form is used only when it runs the same steps as the counter loop:

- `Array#each` and `Array#map` read the length again before every pass and read
  the element by index, so a body that changes the array sees the same elements
  in both forms.
- The receiver is evaluated once. Haxe copies every array expression except a
  plain local, and a counter loop over a local follows a new array assigned to
  that local. The loop keeps the `while` form when its body assigns the local,
  or when a closure captures the local and so could assign it.
- The body must not name the counter or the array copy.
- `break`, `next`, and `return` keep their meaning in a block. `map` collects
  the value of `next` and has no element for `break`, so a collected value that
  contains either keeps the `each` form.
- The `map` form needs `var result = [];` directly before a loop whose body is
  only `result.push(value)`, where `value` does not name `result`. Nothing can
  then read the partial result during the loop.
- A block parameter and a local first assigned in the block are new in every
  pass, so a closure in the body needs no `0.step` scaffolding.

Every other local of a method has a name that no other Haxe local of the
method shares, because Ruby gives the method one scope. A block parameter
is a new variable of its block, so `RubyLocalNames.blockParameter` lets it
take the plain Haxe name again once an earlier block that had the name has
ended: two sibling `for (x in ...)` loops both print `|x|`. A plain name that
a local of the method or an enclosing block parameter still has keeps the
parameter on its `__hx<N>` name, so a parameter never shadows a local that the
block can read or write (RuboCop's `Lint/ShadowingOuterLocalVariable`). The
count of each base grows as before, so every other local keeps its name.
A Ruby lambda is a block, so `RubyLocalNames.blockParameters` applies the
same rule to the parameters of a lambda (`->(x) { ... }`), of a block that a
Ruby method takes (`@:rubyBlockArg`), and of the blocks and lambdas that the
compiler makes, such as `*haxe_args` of a method-value adapter: two sibling
lambdas both print `->(x)`. A lambda nested in one with the same name, or a
lambda that reads an outer local with its parameter's Ruby name, keeps the
`__hx<N>` name. Ruby keywords stay renamed (`end_`). The
`block_parameter_names` differential fixture owns the behaviour, including
Haxe names such as `myValue` and `my_value` that share one Ruby name, and the
`block_parameter_names` snapshot owns the names.

A local that a Ruby block assigns first, while no outer local with the name is
visible, is also a variable of that block alone. `RubyLocalNames.blockLocal`
gives the locals that the compiler makes in a block body the same rule: the
block value and keyword carrier of a method-value adapter (`callable_block`,
`keyword_options`) and the row values of a projection (`projection_values`)
take the plain name again after an earlier block that had it has ended. A
local of the method, a parameter or local of an enclosing block, or a reserved
name with that name keeps the compiler local on its `__hx<N>` name, so the
block never writes an outer local. The `block_local_names` differential
fixture owns the behaviour, and its snapshot owns the names.

Loops outside this rule keep the `while` form: a loop with a key
(`for (i => x in array)`), a range (`for (i in 0...n)`), and the filter shape
`if (cond) result.push(x)`. `Array#select` reads the element again after the
condition runs, so a condition that changes the array would select another
value. A `null` array raises `NoMethodError` in both forms; only the method
named in the message changes. The `array_loop_block_form` differential fixture
owns the behaviour, and the `core_semantics` `LoopCaptureCases` and
`todoapp_rails` `users_controller.rb` snapshots own the generated shape.

A range loop over the characters of a String is the one range that becomes a
block. `for (i in 0...text.length)` reaches the compiler as `var _g = 0; var
_g1 = text.length; while (_g < _g1) { var i = _g++; ... }`. When `text` is a
local and the body reads `text.charAt(i)`, `text.substr(i, 1)`,
`text.charCodeAt(i)`, or `StringTools.fastCodeAt(text, i)`,
`RubyStringLoopLowering` emits one pass of `each_char`, and each read becomes
the block parameter or its `ord`:

```ruby
source.each_char do |character|
  whitespace = ((((character == " ") || (character == "\t")) || (character == "\n")) || (character == "\r"))
end
subject.each_char.with_index do |char, i|
  codes = (codes + char.ord)
end
```

Ruby finds character `i` of non-ASCII UTF-8 text by counting from its start,
so the counter loop took time in proportion to the square of the length; the
block takes linear time (`docs/string-index-units.md`, "Performance"). The
block form needs a body that assigns neither `text` nor `i`, a `text` that no
closure captures, and no use of the counter or the length copy. `i` is then in
range at every read, so the read equals the character that `each_char`
yields, and `break`, `next`, `return`, and the scope of each pass follow the
Array rules above. Any other read, such as `text.charAt(i + 1)`, keeps the
runtime helper. `RubySpecialCalls` asks `RubyStringLoopLowering.read` for each
String read while the loop body is lowered. The `string_char_loop_block_form`
differential fixture owns the behaviour, the `rubyhx_cli_namespace_root`
`text_analyzer.rb` and `runtime_parity` snapshots own the generated shape, and
`npm run test:runtime-scaling` owns the linear growth.

Every other range loop keeps its counter, but not a block for each pass.
Haxe starts the body of `for (i in a...b)` with `var i = g++`, and the Array
key-value loop assigns `key = current++`. A postfix step in value position
needs a block (`i = (g).tap { g = g + 1 }`). In statement position nothing
runs between the copy and the step, so `RubyPostfixStepCopy` emits `i = g` and
then `g = (g + 1)`, when the stepped value is a plain local and the target is
another local. `x = x++` keeps the block form, because it keeps the old value
of `x`. In the same way, an `Array.push` whose value is discarded is Ruby's
`push` alone; only a used value reads `.length`. A Ruby body yields its last
statement, so a push that gives a used block, `if`, `switch`, or `try` its
value keeps `.length` although it is lowered as a statement:
`RubyValueTailLowering` finds those tails, and the statement lowering asks it
before it drops the read. The `range_loop_postfix_copy`,
`array_push_statement`, and `array_push_value_tail` differential fixtures own
this behaviour, and the `array_push_value_tail` snapshot owns the shape.

A loop over any other value with `iterator()` reaches the compiler as `var it
= value.iterator(); while (it.hasNext()) { var x = it.next(); ... }`, which
lowers to `it = HXRuby.iterator(value)` and a `while` over `has_next`. When the
class of `value` is an extern marked `@:rubyEnumerable`, `RubyArrayLoopLowering`
recognises that shape too and emits the same block forms:

```ruby
author.posts.order(id: :asc).each do |post|
  if (!post.is_published)
    break
  end
  titles.push(post.title)
end
```

The marker states that the Ruby value has `each`, and that `each` visits the
elements that `length` and `[index]` give. The bridge reads such a value
through `length` and `[index]`, so both forms visit the same elements, and the
receiver is evaluated once in both. The body must not name the iterator.
`rails.active_record.Relation` carries the marker: Rails sends `each`, `map`,
`length` and `[]` of a relation to its loaded records, and loads them once.
One case differs: a body that calls `reload` or `reset` on the relation it
iterates. `each` goes on over the rows it loaded, as in hand-written Rails;
the bridge would query again on its next `length` read. Every unmarked
iterable keeps the bridge. The `rails_association_traversal` snapshot owns the
generated shape, and its `runtime.rb` runs the loops against ActiveRecord.

Fixed-width Int32 lowering is another target-earned semantic boundary, but it
does not earn an `Int32Plan` or IR node. `RubyArithmeticLowering` owns the typed
decision that a value is `haxe.Int32`, for ordinary code and for views; after that decision, Ruby's
arbitrary-precision Integer only needs a closed structural recipe: centered
modulo for the signed range, low-five-bit shift counts, and an unsigned mask
for logical right shift. `RubyInt32Lowering` owns that recipe without source
typing, mutable state, raw text, printer access, or a dependency back on the
compiler. Exact AST tests own shape and the provenance-locked upstream
`haxe.Int32` fixture owns runtime parity.

Ruby symbol lowering does not earn a plan or a new AST constructor. Literal
symbols retain only their string payload in `RubySymbol`, so
`RubyASTPrinter` alone decides compact `!`/`?`/`=` spelling and escaping.
The printer uses a strict whole-string identifier scan and escapes Ruby's
double-quoted interpolation prefixes as well as control characters. Runtime
`String` values compile once as an ordinary receiver followed by a structural
`to_sym` call. The canonical `PermitSpec` macro path supplies literal field
names, so empty and literal-key nested specs fit the existing `RubySymbolHash`
node.

Ruby constant and member lowering likewise does not earn a semantic plan.
Once `RubyCompiler` has resolved a Haxe type or field, the remaining operation
is ordinary Ruby syntax. `RubyConstantPath` keeps constant syntax distinct from
the deliberately permissive legacy `RubyLocal` node and validates paths before
printing. `RubyMember` already models both reads and assignment places.
`RubyReferenceLowering` owns the small reusable target recipes so the
orchestration root supplies resolved facts instead of assembling target text.
Its `resolvedOwner` constructor preserves the explicit `@:native("self")`
interop contract used by erased route facades; every other owner still becomes
a validated constant path.
Unsupported assignment targets now fail at their Haxe source position rather
than becoming raw Ruby.

This migration intentionally accepts two formatter-only canonicalizations:
the key/value iterator closure prints as explicit `->() { ... }`, and a unary
negative infinity nested in a larger expression prints as
`(-Float::INFINITY)`. Both are ordinary, equivalent Ruby forms and have focused
generated-shape plus runtime evidence. A special layout node would add a second
representation solely to preserve incidental punctuation.

The low-level direct-extern `PermitSpec.nested` path can still present an
expression-valued key. Current hash nodes intentionally carry static string
keys, and one non-canonical fallback does not justify broadening the schema.
Calling `::Hash.[]` or staging an empty hash plus `[]=` would avoid literal
syntax but introduce observable, monkey-patchable method dispatch that a Ruby
hash literal does not perform.
That path therefore remains one explicit raw/print-reembed boundary. A direct
extern fixture verifies its generated shape and real Rails strong-params
behavior. The inventory records its raw node and both rendered children
separately. It remains three explicitly classified sites in the current total
of 270.

The architecture pressure test also considered a broader place plan. An
authored `receiver()[index()] += 5` probe compiled to one receiver temporary,
one index temporary, and a structural read/write, then ran with the expected
`15:1:1` value/call counts. Reflaxe therefore already preserves one-evaluation
place scheduling for normal source. That counter-evidence rejects a
`RubyPlacePlan` until an actual unsupported typed path proves otherwise.

`RubyExceptionLowering` owns this vertical feature without depending back on
`RubyCompiler`. The orchestration entrypoint supplies typed callbacks for
ordinary expression/body compilation, local allocation, and Ruby type naming;
the service returns structural AST plus the exact number of `HXRuby` core
uses it introduced. `RubyCompiler` alone applies those request-local runtime
requirements.

`RubyASTValidator` also rejects declarations inside method/expression bodies,
invalid structural member names, empty `case` arms, and runtime uses whose
intent does not match their helper.

## Exhaustive Child Contract

`RubyASTChildren` is the one authoritative child schema for statements,
expressions, method-parameter defaults, callable arguments, native blocks,
hash fields, and case branches. Its immediate mappers have an explicit case for
every constructor and deliberately have no catch-all. Raw statement and
expression nodes are opaque leaves because the compiler cannot safely infer
children, bindings, or control flow from their target text.

The schema also assigns every nested statement body one of two structural
roles:

- declaration bodies (a file, a module, a class, a `class << self` body, and
  the block of a declaration block such as `class_methods do`) may contain
  modules, classes, methods, singleton methods, attribute, visibility, and
  mixin declarations; and
- executable bodies reject declarations before Ruby punctuation is emitted.
  `require` is the exception among the declaration nodes: Ruby allows it in
  any body.

The schema has two forms with the same exhaustive switches: `map*Immediate`
rebuilds a node from mapped children, and `walk*Immediate` visits the same
children in the same order with the same roles without allocating.
Deterministic preorder walking and validation use the read-only form. The
child tests check, for every constructor, that both forms report the same
interleaved sequence of expression and statement children. `RubyASTValidator`
owns only node-local and cross-node invariants, then delegates child recursion
and role propagation to this schema. Adding or changing an AST constructor
therefore requires an explicit child/scope decision in both forms plus
identity, sentinel-child, walk-and-map agreement, and scope-order evidence in
`npm run test:ruby-ast`.

## Validation Once Per File

`RubyASTPrinter.printFile` validates its file before it prints, in one
read-only pass (`ast_validation` in the stage times). The validator does not
rebuild nodes.

A print-reembed site prints a subtree into a raw node, so the file pass cannot
see inside that text. Those sites call `printEmbeddedExpr` or
`printEmbeddedStatements`: the printer queues the subtree, and the next file
validation checks every queued subtree once, with the same rules and
messages. After the last file is printed, the compiler checks what is still
queued (`validateEmbedded`), before any output is written. Every node is
therefore validated exactly once, and no file is written from an unvalidated
tree. `printExpr` stays the immediate, standalone form for tests.

A malformed embedded subtree now fails at the next file validation rather
than at its print site, with the same message. The one exception is a subtree
that cannot be printed at all, such as a `null` child list: printing it fails
first. Both are internal compiler errors, not user diagnostics. The queue
empties as the print-reembed sites become structural.

## When A Semantic Plan Earns Its Cost

A plan is justified only when it records an observable decision that would
otherwise require synchronized side tables, independent ambient flags, or
target-text inspection.

`RubyCallablePlan` earns that cost for Haxe-owned methods. It composes the
existing `RubyCallableShape`, `RubyBlockSemantics`, and
`RubyKeywordSemantics` results into one request-local plan before AST
construction:

- no block, direct `yield`, or captured `&block`;
- no keywords, direct keyword locals, or a materialized Haxe carrier;
- the validated callable ABI contract;
- the Haxe source position; and
- a reason for every non-obvious representation choice.

Recursive expression lowering sees one scoped callable context containing that
plan plus allocation-dependent keyword local names. The former independent
direct-yield and keyword-carrier ambient states no longer exist. Call-site
blocks, argument kinds, and method values now lower through the existing Ruby
call nodes; copying their `TypedExpr` shapes into this definition plan would
not improve validation.

`RailsCallArgumentPlan` earns a smaller plan for a different reason. A Rails
status may be a symbol or a runtime expression, while a `locals:` value may be
an object literal or a projection from a stable typed carrier. Structural
`@:rubyKwargs` calls and a few still-raw Rails test/Turbo emitters both consume
those source facts. The plan retains only the closed choice, typed value, and
field names, so classification happens once without coupling RubyAST to Rails
or hiding the remaining print boundary. It does not model ordinary calls and
does not justify a general semantic IR.

## Runtime Intent

Every compiler-selected runtime call through `hxrubyCall` or a focused
lowering such as `RubyExceptionLowering` selects a `RubyRuntimeHelper`.
`RubyRuntimePlan.select` attaches one of these closed reasons before a
`RubyRuntimeCall` AST node is created:

- array semantics;
- iterator compatibility;
- numeric semantics;
- primitive conversion semantics;
- reflection semantics;
- string semantics;
- type semantics; or
- exception-boundary semantics.

The same plan selects the runtime receiver: ordinary helpers target `HXRuby`,
while `ExceptionCaught` and `ExceptionWrap` target `HxException`. The
validator recomputes the exhaustive helper-to-intent mapping before printing.
A misspelled helper cannot type-check, a new helper cannot compile without
receiver and intent decisions, and a mismatched use fails before Ruby source
exists. The existing runtime-use counter still owns per-file `require`
placement; it is no longer the first observable record of why a helper was
selected.

## Grouping Of Raw Text

A structural operator node prints its own parentheses. Raw text does not, so
`RubyASTPrinter` reads the outermost operator of a `RubyRawExpr` next to an
operator, as a receiver, or in `? :`, and adds parentheses when it binds too
loosely: `!` before the raw text `a || b` prints `(!(a || b))`. Text that the
printer cannot read as plain operators gets them too. A site that joins printed
text to `.name` or `[...]` calls `printReceiver` in `RubyCompiler`, or
`printEmbeddedReceiver`.

`RubyPrecedence` holds the Ruby operator table. HHX expressions, which print
without unneeded parentheses, use the same table through
`rails.RailsTemplateCode`.

## Raw And Print-Reembed Inventory

[ruby-ast-lowering-inventory.json](ruby-ast-lowering-inventory.json) is
generated from every `RubyRawExpr`, `RubyRawStatement`,
`RubyASTPrinter.printExpr`, `RubyASTPrinter.printFile`,
`RubyASTPrinter.printEmbeddedExpr`, `RubyASTPrinter.printEmbeddedStatements`,
`RubyASTPrinter.printEmbeddedReceiver`, `printInlineExpr`, `printReceiver`, and
legacy inline-statement-renderer source site below
`src/reflaxe/ruby`.

Each category records an owner, executable evidence, and a disposition:

- explicit authorized raw Ruby;
- validated framework artifacts;
- core lowering migration debt;
- callable lowering migration debt;
- compatibility semantic boundaries;
- target declaration migration debt;
- print-reembed debt;
- AST infrastructure; and
- the single final output boundary.

Each entry is keyed by a stable site identity: the file, the enclosing
function, the token, the trimmed text of the source line, and the occurrence
of that text within the function. The committed file stores no line or column
numbers and orders entries by that identity. An edit elsewhere in a file
therefore leaves the inventory byte-identical, and two compiler changes
conflict in the JSON only when they change neighbouring sites. The gate still
fails when a site has no entry, when an entry has no site, or when a site
moves to another function or changes its text. Its diagnostics print the
current `file:line:column` of each unlisted site, and it re-proves these
properties in memory against `RubyCompiler.hx` on every run.

Regenerate only when the gate reports a stale inventory, and review the
classified diff:

```bash
UPDATE_RUBY_AST_INVENTORY=1 npm run test:ruby-ast-inventory
npm run test:ruby-ast-inventory
```

The gate also asserts the completed structural source contracts and forbids the
removed raw/ambient paths. Raw-node count alone must never be used to claim
compiler quality: an authorized native seam can be correct, while one
print-reembedded semantic transform can be dangerous.

## Contributor Rule

When adding lowering:

1. Keep Haxe meaning in `TypedExpr`.
2. Use or add a closed `RubyAST` form for ordinary Ruby syntax.
3. Update `RubyASTChildren` and its exhaustive child/scope tests for every new
   constructor or nested child carrier.
4. Add a focused semantic plan only when it records an observable target
   decision that needs validation before AST construction.
5. Give every hxruby helper use a closed runtime intent.
6. Do not print an AST subtree for insertion into another raw node.
7. If raw Ruby is genuinely required, keep it at an explicit authority seam,
   document why structure is impractical, and update the inventory owner and
   focused evidence.
8. Preserve source-positioned fail-closed diagnostics for unsupported Haxe
   input.

## Remaining Incremental Debt

The inventory intentionally keeps future work visible. Rails artifact IRs,
the remaining declarations listed below, and remaining framework/template
adapters should move in independently tested slices under the compiler
decomposition epic `haxe_ruby-0yfx`. Ruby
`ensure` should be admitted only when an actual source or framework producer
owns its semantics. This work does not require:

- a C-like control-flow graph;
- a universal runtime IR;
- a ban on checked native/raw boundaries;
- a rewrite of `RubyCompiler`; or
- coupling the core AST to Rails-specific domain concepts.

`haxe_ruby-0yfx.8` made the concern `class_methods` block and the accessors
of a `dynamic function` structural (see above). It left nine inventory entries
in three places raw on purpose. Each prints an operator without the
parentheses that `RubyASTPrinter` writes around every `RubyBinary` and
`RubyUnary`, and a refactor must not change the generated shape:

- `compileMathConstantField`: the value `-Float::INFINITY`. The structural
  read of `Math.NEGATIVE_INFINITY` prints `(-Float::INFINITY)`, and the
  printer cannot drop those parentheses in every position: as a receiver,
  `-Float::INFINITY.to_s` means `-(Float::INFINITY.to_s)`. A second node for
  the same value would exist only to keep the punctuation of the declaration,
  so the fixed declaration text stays, classified once by
  `RubyReferenceLowering.mathConstant`. Its accessor and assignment are
  structural.
- `compileIncrementExpr`: `(x).tap { x = x + 1 }` and `(x = x + 1)` print the
  sum without parentheses, also inside the Int32 clamp
  (`(((x + 1 + 0x80000000) % 0x100000000) - 0x80000000)`), and the block
  holds an assignment on one line. `RubyPlaceLowering.stepValue` has the
  structural form, `(x = (x + 1))`, for the targets it binds first.
- `RubyStaticInitOrder`: the loader line
  `require_relative ... unless caller_locations.any? { |frame| frame.absolute_path == ... }`
  and the two `if __FILE__ == $PROGRAM_NAME` guards of `main.rb` print `==`
  and `&&` without parentheses, as hand-written Ruby does.

All three need a printer that leaves out the parentheses that Ruby precedence
does not need; the loader line also needs a modifier `unless`, and the guards
a global-variable leaf. Such a printer changes generated output in almost
every file (`if (a < b)` becomes `if a < b`), so it belongs in an
output-changing slice of its own, not in a refactor.

The Rails artifact bodies (models, controllers, mailers, jobs, channels)
remain Ruby text built from lines, and print their compiled members with
`printEmbeddedStatements`.

The final two `core-lowering-migration` entries belonged to ActiveRecord
projection and grouped-count result shaping. That Rails-owned slice now builds
complete structural `map` and `each_with_object` blocks through
`RailsActiveRecordResultLowering`; it no longer prints a partial query tree and
inserts the resulting text into a larger raw expression. This closes the core
category without pretending that the separately classified Rails artifact,
compatibility, declaration, and explicit escape boundaries are also complete.

Template Ruby follows the same rule. The ERB printer hands a function, an
object literal, or a block to the ordinary compiler, and
`printTemplateRubyExpr` lowers it in a new local-name scope that
`RailsTemplateRubyScope` builds for the template: template locals keep their
ERB names, `locals.field` is the partial local, and a local of the subtree
that collides with an ERB local gets the normal `__hx<N>` suffix. Identity
blocks are recognized on the typed AST by `RubyIdentityCarrier`. No printed
text is rewritten: the former `__hx<N>` regex and the printed-`begin` matcher
are gone, and the inventory check forbids them. The one remaining print, the
ERB tag text itself, stays `print-reembed-debt` until templates have their own
IR.

Focused evidence for this contract includes:

```bash
npm run test:ruby-ast
npm run test:active-record-model
npm run test:ruby-structural-references
npm run test:ruby-interop
npm run test:action-controller-params
npm run test:ruby-compiler-decomposition
npm run test:ruby-loop-control
npm run test:ruby-ast-inventory
npm run test:switch-cases
npm run test:exception-flow
npm run test:ruby-unsupported-expressions
npm run test:ruby-owned-blocks
npm run test:ruby-keyword-rest
npm run test:ruby-callable-inheritance
npm run test:ruby-callable-abi-example
npm run test:runtime-usage
npm run test:runtime-minitest
npm run test:unitstd-ruby
npm run test:snapshots
```
