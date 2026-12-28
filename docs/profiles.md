# Ruby Authoring Profiles

`reflaxe.ruby` supports two application authoring profiles:

1. **Portable stdlib-first**
2. **Ruby/Rails-first** (`ruby_first`)

Both are supported today.

## Existing Defines

```bash
-D reflaxe_ruby_profile=ruby_first|portable
```

Aliases are also accepted:

```bash
-D reflaxe_ruby_profile=idiomatic   # legacy alias for ruby_first
-D ruby_first
-D ruby_idiomatic
-D ruby_portable
```

The default profile is `ruby_first`. The older `idiomatic` spelling remains accepted for compatibility, but new docs, examples, and tests should prefer `ruby_first`.

These defines are compatibility-stable public inputs. They should be treated as semantic intent and lint/codegen guardrails, not as separate compiler backends.

## Core Model

Profiles are semantic contracts, not prettiness levels.

`reflaxe.ruby` has one compiler pipeline. Profiles should not fork the compiler into unrelated generated-code engines.

Both profiles should emit idiomatic Ruby whenever that is compatible with their contract. `portable` does not mean "unidiomatic Ruby"; it means Haxe semantics win when Haxe behavior conflicts with Ruby or Rails conventions. `ruby_first` means Ruby/Rails shape wins when the compiler has a legitimate target-specific choice.

Use this decision rule:

| Profile | Conflict winner | Use when |
| --- | --- | --- |
| `portable` | Haxe semantics and cross-target reuse | You are porting shared Haxe code, validating std behavior, or want accidental Ruby/Rails coupling surfaced. |
| `ruby_first` | Ruby/Rails conventions | You are writing Ruby-first or Rails-first code and want native Ruby shapes by default. |

For prose and user education, prefer saying **Ruby-first** or **Rails-first**. Keep `idiomatic` only as a compatibility alias.

## Current Approach vs Profile-Based Backends

The current approach is Ruby-specific:

- Use normal Haxe source shape, imports, externs, Rails mode, strict flags, and local metadata to communicate intent.
- Preserve one compiler pipeline because Ruby does not need separate backend engines for these contracts.
- Let both profiles generate idiomatic Ruby where safe.
- Use profile values as semantic guardrails only where the compiler has a real, tested difference.

Avoid turning profiles into broad backend switches.

| Approach | How it works | Benefits | Costs / risks | Recommendation |
| --- | --- | --- | --- | --- |
| Current Ruby approach | Existing `reflaxe_ruby_profile` define records semantic intent; source shape and Rails/interop APIs do most of the work. | Stable public contract; supports mixed projects; avoids `metal` confusion. | The profile must keep earning its existence with real checks or codegen choices. | Keep, but document as one-pipeline semantic intent. |
| Elixir-style no profile define | No global authoring-profile define; docs/examples/strict flags communicate intent. | Minimal config; best for highly mixed apps. | Would churn existing Ruby public contract and aliases. | Not worth changing right now. |
| Separate profile backends | Different generated-code engines per profile. | Clear if the target truly has different runtime models. | Too much complexity for Ruby; encourages false “idiomatic vs unidiomatic” thinking. | Avoid. |

If future profile behavior is added, it should answer “which semantic/lint contract applies?” rather than “which compiler backend should run?”.

## `portable`

`portable` is the Haxe-semantics-first contract.

Expected behavior:

- Preserve Haxe std and core semantics over Ruby convenience when they differ.
- Use Ruby idioms where they are behavior-preserving.
- Prefer runtime helpers when Ruby core behavior would drift from Haxe behavior.
- Keep target-specific imports and raw `__ruby__` usage visible to policy checks.
- Treat `ruby.*` and `rails.*` surfaces as explicit non-portable choices unless an allowlist or boundary policy says otherwise.

Good candidates for portable-specific enforcement include:

- `Array` edge cases such as `splice`, `slice`, negative indexes, and mutation behavior.
- `String` edge cases such as negative and out-of-range positions. The index
  unit itself is the code point in both profiles
  ([`docs/string-index-units.md`](string-index-units.md)).
- `Reflect` field access, anonymous object semantics, and `Hash`/object differences.
- `Std.string` formatting for target-native values.
- enum/reflection metadata retention.
- exception normalization where Haxe and Ruby diverge.

## `ruby_first`

`ruby_first` is the Ruby-first contract. `idiomatic` is a compatibility alias for this same contract.

Expected behavior:

- Prefer Ruby-native `Array`, `Hash`, `String`, `Integer`, `Float`, and `Proc`/lambda shapes where safe.
- Prefer snake_case methods and locals, CamelCase constants, keyword arguments, blocks, and Rails-friendly file layout.
- Keep the runtime minimal when Ruby core can provide equivalent behavior.
- Treat `ruby.*`, `rails.*`, and framework-owned abstractions as first-class APIs.
- Preserve Haxe semantics where practical, but do not block useful Ruby/Rails shapes solely because another target would not expose them.

## Int Arithmetic

Haxe leaves `Int` overflow to the target (Haxe manual, section 2.1.2). The JS,
Python, and PHP targets do not wrap; the interpreter and the JVM target wrap at
32 bits. Ruby's `Integer` has no fixed width, and both profiles keep it that
way, so the generated arithmetic stays plain Ruby:

- `Int` results are not wrapped. `2147483647 + 1` is `2147483648`.
- `Std.int` truncates toward zero and does not wrap. `Std.int(3e9)` is
  `3000000000`.
- `x >>> n` uses the unsigned 32-bit view of `x`, so `-1 >>> 0` is
  `4294967295`, as on JS and Python. `<<` keeps a 32-bit result, and shift
  counts use their low five bits.
- `Std.isOfType(v, Int)` is true for any Ruby `Integer`, and for a `Float` that
  is finite, has no fraction, and fits in 32 bits (`1.0` is an `Int`, `1.5` and
  `3e9` are not). This is the rule of the other Haxe targets. A typed
  `catch (e:Int)` uses the same check.
- `%`: `portable` gives the Haxe remainder, which has the sign of the dividend
  (`-7 % 3 == -1`). `ruby_first` keeps Ruby's floor modulo (`-7 % 3 == 2`).
  Ruby's `%` raises `ZeroDivisionError` when the divisor is zero, for a `Float`
  too, where `portable` gives `NaN`.

Use `haxe.Int32` or `haxe.Int64` when code needs fixed-width overflow. The
compiler wraps `haxe.Int32` results at 32 bits in both profiles. The
differential fixtures `int_overflow_wrap` and `int_modulo_sign` check these
rules against the interpreter.

## Equality

Haxe `==` compares arrays, structures, class instances, and enum values that
carry arguments by identity. Ruby `Array#==`, `Hash#==`, and `Data#==` compare
contents. Both profiles use the Haxe rule, because a `true` result for two
separate values is a wrong answer and not a Ruby convention:

- Where the static type proves a reference type (`Array`, a structure, a
  Haxe-owned class or interface, `Map`), `a == b` is `a.equal?(b)`.
- Where it proves a value type (`Int`, `Float`, `Bool`, `String`, an enum
  without constructor arguments, a function), `a == b` stays Ruby `==`. A
  comparison with `null` or with a constructor without arguments, such as
  `shape == Dot`, also stays `==`.
- Only `Dynamic` operands, type parameters, and two values of an enum that has
  constructors with arguments call `HXRuby.dynamic_equal?`. It compares a Ruby
  `Array`, a `Hash`, and an enum value with arguments by identity, and uses
  Ruby `==` for all other values.
- `Array.indexOf`, `lastIndexOf`, `remove`, and `contains` use the same rule.
  `contains` stays `include?` for value types and becomes
  `any? { |item| item.equal?(needle) }` for reference types.
- `Type.enumEq` looks inside an argument that is an enum value and compares
  every other argument as `==` does, so `Type.enumEq(A([1]), A([1]))` is false.
- `Reflect.compare` gives 0 only for equal values. Two arrays, structures, or
  enum values with the same contents give another number. An `EnumValueMap`
  finds a key by its contents, but an array or structure key argument as above.

Ruby-owned types keep Ruby `==` in both profiles: extern classes, `ruby.*` and
`rails.*` std types, classes with `@:rubyNoEmit` or a `@:rails*` artifact
metadata, and Haxe classes that extend one of them. An ActiveRecord model
therefore still compares by primary key. A Ruby `Array` or `Hash` that reaches
Haxe code as `Dynamic` compares by identity; give it an extern type or compare
its fields when a comparison of contents is needed.

One case is outside the rule because Haxe does not specify it: two closures
of one bound method (`a.method == a.method`) are equal in Ruby and not in the
interpreter. Use `Reflect.compareMethods` for that comparison. The
differential fixture `area_reference_equality` checks the rule against the
interpreter.

## Array Index and Checked Cast

Both profiles keep the Haxe result for a negative array index and for
`cast(value, Type)`. The Ruby result would be a wrong value with no error, so
`ruby_first` does not keep it.

- A read at a negative index gives `null`. Ruby would count from the end. A
  read past the end gives `null` in both languages.
- A write at a negative index throws the String `Negative array index: -1`.
  Ruby would replace an element counted from the end.
- `cast(value, Type)` gives the value back when it is `null` or of the type,
  and throws the String `Class cast error` otherwise. It uses the type test of
  `Std.isOfType`, so a whole-number `Float` passes `cast(value, Int)`. The
  unchecked form `cast value` stays free of a runtime check.

The generated Ruby stays `array[index]` when the compiler can prove that the
index is not negative: a literal, a length, a local that only holds such values
(a loop counter), sums and products of those, `array[array.length - 1]`, and a
local that is never reassigned after the code compared it with a constant
(`if (i < 0) return;` or `if (i >= 0) ...`). In other cases a read is `index < 0 ? nil : array[index]` for plain names or
`HXRuby.array_get(array, index)`, and a write is
`array[HXRuby.array_write_index(index)] = value`. A cast to a class that the
static type already has emits no check. Otherwise, a checked cast to a
compile-time-only class or enum without a Ruby constant fails at compile
time. Both profiles still accept type annotations and unchecked casts
that need no constant.

A value typed `Dynamic` can hold a Ruby `Hash`, where a negative Integer is a
plain key, so the helpers refuse a negative index only when the receiver is an
`Array`. A write passes the receiver to the helper:
`holder.items[HXRuby.array_write_index(index, holder.items)] = value`. A
receiver that is not free to evaluate twice, such as a call, is bound to a
local first: `(index_receiver = make().items)[HXRuby.array_write_index(index,
index_receiver)] = value`. Write `array[array.length - 1]` for the last
element; it is portable and stays plain Ruby.

The differential fixture `area_cast_index` checks these rules against the
interpreter.

## Null And Basic Types

Haxe types the Ruby build with the rules of a static target, and the generated
Ruby keeps the values of a dynamic target. Both profiles use this contract.

Haxe 4.3.7 gives each build a platform configuration. A build with no built-in
target, which is how every Reflaxe target runs, gets the default
configuration, and its `static` flag is set (`default_config` in
`src/context/common.ml`). Haxe 4.3 has no macro call that changes the flag:
`haxe.macro.Compiler.getConfiguration()` only reads it. The Reflaxe targets
for Lua, GDScript, and Elixir do not change it either.

The flag has these effects, and all of them are in the Haxe typer and
optimizer, before this compiler sees the program:

- `null` is refused where the type is `Int`, `Float`, or `Bool`:
  `var i:Int = null`, `f(null)`, and `i == null` stop with `On static
  platforms, null can't be used as basic type Int`. Use `Null<Int>` for a
  value that can be absent. This is stricter than the interpreter, and no
  accepted program gets a different result from it.
- `#if static` is true. It tells library code the truth about the typer: code
  in an `#else` branch that writes `null` into an `Int` would not compile.
- A call of an `inline` function does not test an `Int`, `Float`, or `Bool`
  argument for null before it uses the parameter default
  (`src/optimization/inline.ml`). `inline function f(x:Int = 7)` gives null
  for a null argument, where the same function without `inline` gives 7 in
  Ruby and on the interpreter. To get the default, declare the parameter
  `Null<Int>` or pass a value that is not null.

At run time an `Int`, `Float`, or `Bool` that has no value is `nil`, as it is
`null` on the interpreter and on the JS, Python, PHP, and Lua targets:

- An instance or static field without an initializer is `null`, not `0`,
  `0.0`, or `false`.
- A read past the end of an `Array`, `pop` or `shift` on an empty `Array`, and
  a missing `Map` key give `null` (see
  [Array Index and Checked Cast](#array-index-and-checked-cast)).
- A `Null<T>` or `Dynamic` value that holds `null` stays `null` when the
  program assigns it to a `T`. A static target would make it `0`.
- A parameter default replaces a missing argument and a null argument, except
  in the `inline` case above.

Thus the type `Int` does not prove that a value is present: initialize each
field, and read a possibly absent element into a `Null<Int>` and test it.

The compiler does not add zero values to make the run time agree with the
flag. An absent `Int` would then be `0` in Ruby and `null` on the interpreter,
which is the reference for the differential lane. Each conversion from
`Null<T>` to `T` and each element read would need a default (`value || 0`,
`array.fetch(index, 0)`), and Ruby and Rails code that reads a generated
object would get `0` where it expects `nil`.

An `Int` can also hold a whole-number `Float`: `1.0` in JSON, an unchecked cast,
or a quotient that went through `Dynamic`. It counts, compares, indexes, and
prints as the `Int`. A `Map<Int, T>` gives such a key its `Integer`, so
`names[o.id]` finds the entry of 1 when `o.id` is `1.0`. A `Float` with a fraction
stays a key of its own; the interpreter drops the fraction. The values that
`haxe.Json.parse` gives do not change, so a view and `Type.typeof` still see the
`Float`. The differential fixture `json_whole_float_as_int` checks it.

The exact correction is a dynamic platform configuration. It needs Haxe 5
(`--custom-target` with `haxe.macro.Compiler.setPlatformConfiguration`), which
this compiler does not support yet. With that configuration, Haxe 5.0.0
preview 1 accepts `var i:Int = null` and gives the default for the `inline`
case, and `#if static` stays true because Haxe defines it before macros run.

The differential fixture `null_basic_type_values` checks the run-time values
against the interpreter. The fixture `target_static_define` holds the
`#if static` line and the `inline` default, and is listed as an intentional
difference.

## Bytes And Dates

`haxe.io.Bytes` has the whole Haxe API, and a position out of range gives the
result of the interpreter in both profiles: `get` gives null, `set` does nothing,
and `blit`, `fill`, `sub`, `getString`, and each number of more than one byte throw
`haxe.io.Error.OutsideBounds`. `getData()` is the store itself, an `Array<Int>`.
`Encoding.RawNative` is UTF-8, because it names the form that the platform has in
memory. The interpreter and Python do the same; the JavaScript, Java, and C#
targets use UTF-16 for it. The fixtures `bytes_api` and `bytes_streams` check this.

A `Date` field out of its range moves the next field: `new Date(2024, 0, 32, 0, 0,
0)` is the first of February, and `Date.fromString("2024-13-01")` is in January
2025. The fixture `date_field_overflow` checks it.

## Text Output And Trimming

Two std functions have a Ruby method that is the natural spelling and that
differs from Haxe in one edge case. `ruby_first` keeps the Ruby method;
`portable` keeps the Haxe result.

- `Sys.println(text)`: Haxe writes the text and then one newline, always. Ruby
  `puts` adds no newline when the text already ends in one, so
  `Sys.println("a\n")` prints one line break in `ruby_first` and two in
  `portable`. `ruby_first` emits `puts(text)`. `portable` emits `puts(text)`
  only when the compiler can prove that the text does not end in a newline (a
  literal, a number, a `Bool`, `Std.string` of one, a `+` whose right side is
  one, or `cond ? a : b` whose two branches are), and `print(text, "\n")`
  otherwise. `this` is not proven: its `toString` can end in a newline.
- `StringTools.trim`, `ltrim`, and `rtrim`: Haxe removes the characters 9 to 13
  and the space. Ruby `strip`, `lstrip`, and `rstrip` remove NUL too, so
  `StringTools.trim("x\x00")` is `"x"` in `ruby_first` and keeps the NUL in
  `portable`. `ruby_first` emits the Ruby method. `portable` emits
  `gsub(/\A[\t-\r ]+|[\t-\r ]+\z/, "")` (or the one-sided `sub`).

A function value such as `var f = StringTools.trim` or `Sys.println` follows
the same rule as a direct call. The differential fixture
`std_println_trim_profile` checks both rules against the interpreter.

## String Positions

Every `String` position and length counts Unicode code points in both
profiles. This is the unit of Ruby `String#length` and `String#[]` and of the
Haxe interpreter, so the two profiles have no reason to differ.
`"a😀b".length` is 3, and a position from `indexOf` is valid for `charAt`,
`charCodeAt`, `substr`, and `substring`. UTF-16 targets such as JavaScript
count 4 for that text; code that must agree with them on a limit counts UTF-16
code units explicitly.

[`docs/string-index-units.md`](string-index-units.md) records the decision, the
interpreter evidence, the rule for each API, and the differences that stay
(Unicode full case mapping for `toUpperCase`, and no half surrogate pairs).
The differential fixture `string_index_units` checks the rules against the
interpreter.

A null String also gives the interpreter result in both profiles. A member
such as `charAt` raises `NoMethodError`. `StringTools.lpad` raises, and `rpad`
pads the text `null`. Each ordered comparison (`<`, `<=`, `>`, `>=`) with
`null` on one side is false, and `Reflect.compare` gives `-1` when one side is
`null`. See
[the rules for each API](string-index-units.md#the-rules-for-each-api); the
fixtures `null_core_receivers`, `null_string_pad`, and `null_compare` check
them.

## Dynamic Addition

Haxe `+` on a `Dynamic` operand concatenates when either value is a String and
adds numbers otherwise. Ruby `+` raises `TypeError` for a String and a number.
Both profiles call `HXRuby.dynamic_add` when an operand can hold any value:

- an operand typed `Dynamic`, also behind a typedef or `Null<Dynamic>`; and
- a read from a local that is initialized from a Dynamic value. In
  `var o = haxe.Json.parse(text); o.d + o.e` the typer does not give `o` the
  type `Dynamic`. It infers the structure `{d:Int, e:Int}` from the `+`, and no
  check runs at the assignment. The local itself, its fields, their elements,
  and a local that copies one of them (`var d = o.d;`) count as such a read.
  `+=` follows the same rule.

The compiler cannot see whether such a local has a type annotation, so
`var count:Int = o.count; count + 1` calls the helper too. All other typed
operands keep plain Ruby `+`: a parameter, a class field, the result of a
call or of an operator, and a `haxe.Int32` value. To keep plain `+`, pass the
value through a function with a typed result first.
The differential fixture `dynamic_add_fields` checks the rule against the
interpreter.

A parameter of a lambda is such a read too, where the lambda goes to a place
whose parameter is `Dynamic`, or to a place that is `Dynamic` itself. In
`var f:Dynamic->Dynamic = x -> x + 1` Haxe types `x` as `Int`, and `f("q")` is
`q1`. This holds for a local, a variable of a class, an assignment, an argument,
a `return`, a map value, and a part of an array or object literal, and for a
parameter that Haxe types as `Int`, `Float`, or `String`. In
`reduce(list, (a, b) -> a + b)` with `list:Array<Dynamic>`, Haxe selects `Int` for
the type parameter `T`, and the compiler uses the type of `list`. The result of
that call keeps its static type `Int`: for `reduce(...) + 1`, declare
`var total:Dynamic = reduce(...)` first. The differential fixtures
`dynamic_lambda_parameters` and `dynamic_lambda_places` check the rule.

A String `+` has the same care. In `var user = haxe.Json.parse(text);` Haxe
infers the type String for `user.id` from `"id: " + user.id`, and the value can
be a number. Such an operand is `HXRuby.stringify(...)`, not the
`(name || "null")` of a typed String. The rule covers the reads above, an
unchecked `cast` of a Dynamic value, and `cond ? a : b` with a Dynamic branch.
The differential fixture `dynamic_text_concat` checks it.

Haxe does not define `+` for two values that are no numbers and no Strings, and
does not define `-`, `*`, `/`, `%`, or the bit operators for a value that is no
number. The interpreter raises, JavaScript converts, and both profiles keep the
Ruby operator: `[1] + [2]` is `[1, 2]`, `"ab" * 2` is `"abab"`, `[1] - [1]` is
`[]`, and `/` reads a null or a text as a number (`null / 2` is 0). Test the type
before such an operation.

## Dynamic Comparison

`<`, `<=`, `>`, and `>=` with an operand that can hold any value (the same reads
as in [Dynamic Addition](#dynamic-addition)) call `HXRuby.dynamic_compare`, in
both profiles. Two numbers or two Strings compare as with static types. Ruby
raises for null, a Bool, an array, a structure, and two values of different
kinds; the interpreter finds them unordered, and each operator is false. So
`if (d.age > 18)` does not run when `age` is null. A value is equal to itself for
`<=` and `>=`, and false comes before true. JavaScript converts the values
first, so `null < 1` is true there. A Ruby object with an order of its own
(`<=>`: a `Time`, a `BigDecimal`) keeps it.

A `Null<Int>` or `Null<Float>` operand keeps the plain Ruby operator, which
raises for null: `counts[key] > 3` needs `counts.exists(key)` or
`(counts[key] ?? 0) > 3`. The differential fixture `dynamic_ordering` checks the
`Dynamic` rule.

## Members Of A Dynamic Value

A member that is read or called on a value without a static Array or String
type is looked up at run time, in both profiles. The compiler emits
`HXRuby.reflect_field(value, "name")` for a read, and
`HXRuby.called_field(value, "name", 2).call(a, b)` for a call with two
arguments; see [Arguments Of An Untyped Call](#arguments-of-an-untyped-call). Where the
code needs the value of the member, as in `d.count == 2`, the compiler emits
`HXRuby.attribute_field(value, "name")`; see
[Untyped Members As Values](#untyped-members-as-values). The value decides the
meaning:

- A structure (a Ruby Hash) gives the field, or null.
- An Array or a String gives `length` and the Haxe methods (`push`, `indexOf`,
  `charAt`, ...), with the same behavior as typed code. Any other name is null.
- A class instance gives the variable or the bound method. A variable that was
  never assigned gives null. Ruby gives each object methods such as `hash`,
  `display`, `then`, and `freeze`. They are no members of a Haxe value: a read
  gives null and `Reflect.hasField` gives false, for a class instance, a class,
  an enum value, a number, a `Bool`, and a function. A call such as `d.freeze()`
  still runs the Ruby method, where the interpreter raises.
- `message` of an exception is its text, also of a Ruby one, so
  `catch (e:Dynamic) log("failed: " + e.message)` works as on JavaScript. The
  interpreter gives null there.
- Another Ruby object gives the bound method (a field `userId` can be the
  method `user_id`, see the next section), also for an accessor such as a
  Struct member: Ruby cannot tell a value from an action, and a lookup by name
  never runs `destroy`. Where the code needs a value, an accessor gives its
  value. To read the result of any other method, call it, or give the value a
  structure type; see [Fields Of A Structure](#fields-of-a-structure).

A write `d.foo = 1` on an Array or a String raises `NoMethodError`, as on the
interpreter: neither has a field that keeps the value. `d.length = 1` on an Array
changes its size. `Reflect.setField` on such a value stays quiet and does nothing
that Haxe code can see, because its name can come from data. The differential
fixture `dynamic_core_value_writes` checks the write.

This applies to a `Dynamic` receiver, to a structure-typed receiver, and to a
local with an inferred structure type such as
`var list = haxe.Json.parse(text); list.length`. A read of a structure field
that is no function uses `HXRuby.value_field`, with the same lookup for every
Haxe value; the next section gives that rule and an opt-in exception.
`Reflect.field` uses the lookup of `HXRuby.reflect_field`. A receiver with a
static `Array` or `String` type keeps the
direct Ruby call. One name keeps one lowering for every Dynamic value because
its helper accepts any value: `keyValueIterator()` is
`HXRuby.key_value_iterator(value)`. Read as a value
(`var f = value.keyValueIterator;`), it is looked up as every other member is.

`toString()` of a Dynamic value is such a lookup, as on the interpreter. A
String, an Array, a Map, an object of a class with `toString`, and a
structure with a `toString` function give their text. Null, an `Int`, a
`Float`, a `Bool`, an enum value, a function, a class or enum used as a value,
and an object or structure without `toString` raise. A Ruby object that has no
Haxe class has no Haxe `toString` either. `Std.string(value)` gives the text
of every value, the Ruby `to_s` of a Ruby object included. The differential
fixture `dynamic_to_string` checks the rule.

A method that a structure type declares (`function size():Int;`) is a direct
Ruby call on the value, because the value is usually an object of a class
with that method. The value can also be an object literal, which is a Ruby Hash.
An iterator is the most frequent example: `{hasNext: () -> i < n, next: () -> i++}`
is an `Iterator<Int>`. When some object literal of the program has the fields of
the structure, the compiler emits
`HXRuby.method_receiver(value, "hasNext").has_next()`. The helper gives an object
back as it is, and for a literal it runs the function of the field, also when a
Hash has a method of that name (`size`, `delete`). In a program without such a
literal the call stays direct. The compiler looks at literals only: a structure
that code fills later with `Reflect.setField`, or a Hash that Ruby code makes,
does not count. The differential fixture `structure_method_literals` checks the
rule.

A structure whose every field is a String member, or whose
every field is an Array member, can also hold a String or an Array, which do
not define the Haxe names. A call and a method value of such a structure
(`{function toString():String;}`, `{function push(x:Int):Int;}`) look up the
member as above. Field types are not compared.
The differential fixture `area_dynamic_dispatch` checks the rule against the
interpreter, and `core_method_values` checks the structure calls.

## Arguments Of An Untyped Call

A call is untyped when Haxe does not know the type of the function: `f(1)` with
`f:Dynamic`, `d.run(1)` with `d:Dynamic`, `d[0](1)`, and `Reflect.callMethod`.
Haxe passes null for each argument that such a call leaves out, and Ruby raises
`ArgumentError`. Both profiles use the Haxe rule, and `HXRuby.callable` has it:

```haxe
var plain:Dynamic = (a:Int, b:Null<Int>) -> '$a $b';
plain(1); // 1 null
```

```ruby
HXRuby.callable(plain, 1).call(1)
```

- A lambda, a method of a Haxe class, a static function, a constructor, and an
  enum constructor get nil for each missing argument. A parameter with a default
  value uses the default.
- A method that Ruby code defines keeps the Ruby rule: a missing argument raises
  `ArgumentError`. A member of a String or an Array does too: `d.join()` without
  a separator is an error, as on the interpreter.
- A call with too many arguments raises, as on the interpreter. JavaScript
  ignores the extra arguments.
- When a Ruby object declares the member as data (a Struct member, an
  `attr_accessor`, a Data member) and the member holds a function, a call with
  arguments runs that function: `d.handler(4)`. `d.handler()(4)` does the same.
  `d.handler()` without arguments gives the function, because it is also the way
  to read a member (`d.name()`). Give `d` a structure type with
  `var handler:Void->Void;` to run a function without parameters.

A call through a function type (`f:Int->Void`) is a plain `f.call(1)`, because
the compiler checked the arguments. A write `d.length = 1` on an Array in a
`Dynamic` value changes its size, as on the interpreter. The differential
fixture `untyped_call_arguments` checks these rules, and
`test/fixtures/ruby_interop/structure_objects` checks Ruby objects.

## Truth Of An Untyped Value

`if (d)` with `d:Dynamic` uses Ruby truth: only null and `false` are false. Haxe
does not define the other values, and its targets differ. `0` is true in Ruby
and false on the interpreter and JavaScript; a text such as `"x"` is true in
Ruby and JavaScript, and false on the interpreter. Write the comparison:
`if (d.count != 0)`, `if (d.user != null)`.

## Regular Expressions

An `EReg` is a Ruby `Regexp`. Haxe patterns use the syntax of Perl, and
`HXRuby.regexp_source` writes what Ruby spells in another way:

- `^` and `$` match at each line only with the `m` option, or after `(?m)`.
- `(?s)` lets `.` match a newline. Options in the pattern (`(?i)`, `(?m:...)`,
  `(?s-i)`) work up to the end of their group, in each later branch too.
- A named group has a number, and so has a plain group beside it:
  `(?<year>\d+)-(\d+)` gives `matched(1)` and `matched(2)`. `(?P<name>...)`,
  `\k{name}`, and `(?P=name)` work.
- `[` and `&&` are characters in a class, as in `[[(]`. A class with `&&[`,
  such as `[a-z&&[^aeiou]]`, stays a Ruby intersection.
- `\Q...\E`, `\N`, `\pL`, `\x{1F600}`, `\g1`, and `\g{-1}` work.

These differences from the interpreter stay:

- `\w`, `\d`, and `\s` know ASCII only, as on JavaScript.
  `~/\w+/.match("café")` finds `caf`; the interpreter finds `café`. Use
  `new EReg("[\\p{L}\\p{N}_]+", "")`, which means the same on both. Haxe refuses
  `\p` and some other escapes in a `~/.../` literal.
- `\h` is a hexadecimal digit in Ruby and a space or a tab on the interpreter.
- `a{,2}` is `a{0,2}` in Ruby and plain text on the interpreter. `a{2}+` repeats
  in Ruby and is a possessive `a{2}` there.
- The `i` option finds `ß` for `ss`.
- Ruby refuses `(?R)`, `(?1)`, and `(?|...)`. Unknown options are ignored.

The differential fixtures `ereg_pattern_syntax` and `ereg_anchors` check the
rules.

## Ruby Exceptions In A Haxe Catch

`catch (e:Dynamic)` and `catch (e:haxe.Exception)` are `rescue StandardError`, in
both profiles. That is what a plain Ruby `rescue` catches, and it includes every
Haxe exception. An exception outside `StandardError` goes through:

- `Interrupt`, `SignalException`, and `SystemExit`: a wildcard that caught them
  would stop Ctrl-C, `exit`, and the shutdown of a web server.
- `NoMemoryError`, and the errors that `Timeout.timeout` and `rack-timeout`
  raise to leave a block.
- `NotImplementedError`, `LoadError`, and `SystemStackError`. The interpreter
  catches an endless recursion; Ruby reports it as an uncaught error.

To catch one of them, name it with an extern that extends `ruby.Exception`:

```haxe
@:native("NotImplementedError")
extern class NotImplemented extends ruby.Exception {}

try plugin.run() catch (e:NotImplemented) Sys.println(e.message());
```

The clause is then `rescue StandardError, NotImplementedError => haxe_exception`.
`test/fixtures/ruby_interop/native_exceptions` checks these rules.

## Reflection Calls That Haxe Leaves Open

Haxe leaves these results unspecified. The interpreter raises, and Ruby gives
null in both profiles, because code on 1.x can depend on the quiet answer:

- `Reflect.callMethod(o, f, args)` when `f` is null or no function, for example
  because `Reflect.field(o, name)` found nothing.
- `Type.createEnum(e, name)` and `Type.createEnumIndex(e, index)` when the enum
  has no such constructor. Test the result for null; a `catch` does not run.

## Method Values Of String And Array Members

A Haxe method value binds its receiver when it is taken (`var f = s.charAt;`),
and a call of the value does what the call of the member does. Both profiles
build the value from the lowering of the call:

- When that call is one Ruby method on the receiver with the same arguments,
  the value is that Ruby method: `s.toUpperCase` is `s.method(:upcase)`,
  `s.toString` is `s.method(:to_str)`, `a.contains` on an `Array<Int>` is
  `a.method(:include?)`, and `a.join` on an `Array<String>` is
  `a.method(:join)` in `ruby_first`. A member that has no special lowering
  keeps its Ruby method (`a.pop`, `a.shift`).
- Otherwise the value is a lambda around the call. `a.push` is
  `a.then { |array| HXRuby.method_value(array, :push, ->(x) { array.push(x).length }) }`.
  `then` evaluates the receiver once, when the value is taken. Its block
  parameter is a new binding each time, so a later assignment to `a`, or the
  next turn of a loop, does not change a value that was already taken. An
  optional parameter defaults to nil, which each helper reads as an omitted
  argument. `HXRuby.method_value` keeps the receiver and the member on the
  lambda, so `Reflect.compareMethods` finds two values of one member of one
  receiver equal, as Haxe does and as a Ruby `Method` is.
- `String.fromCharCode` and the `Reflect` functions have no Ruby class to take
  a method from, so their values are lambdas kept under their full name:
  `HXRuby.method_value(nil, :"String.fromCharCode", ->(code) { (code).chr(Encoding::UTF_8) })`.
  The std classes `Std`, `Sys`, and `StringTools` keep `Owner.method(:name)`.

On a null receiver the value fails as the call fails, as on the interpreter:
a Ruby method fails when the value is taken (`NameError`), and a lambda fails
when it is called. The text helpers behind `charAt`, `indexOf`, and the other
String members read the receiver with `to_str`, so a null String raises
`NoMethodError` (see
[String index units](string-index-units.md#the-rules-for-each-api)). `copy()`
and `toString()` of an Array read the receiver with `to_ary`, Ruby's implicit
Array conversion, which nil does not have: `a.copy()` is `a.to_ary.dup`, and
`a.toString()` is `HXRuby.stringify(a.to_ary)`. `nil.dup` would give nil,
and `Std.string(a)` still gives `null` for a null Array. A value of another
type that reaches a String or an Array through `Dynamic` fails the same way,
as on the interpreter. The differential fixture `null_core_receivers` checks
the calls and the values.

The value of `a.keyValueIterator` has the class type
`haxe.iterators.ArrayKeyValueIterator`, and Haxe inlines that class's
`hasNext` and `next` into a loop over it. `HXRuby.key_value_iterator` gives an
object with the fields that the loop reads (`current` and `array`), and with
the Haxe name and members of the class for an untyped read. It reads the
array as the loop runs, as the Haxe class does, so an element that the loop
adds is visited. The differential fixture `array_key_value_iterator_values`
checks it.

The differential fixture `core_method_values` checks these values in both
profiles. The snapshot cases `core_method_values` and
`core_method_values_portable` show the shapes.

## Fields Of A Structure

A Haxe object literal is a Ruby Hash with String keys: `{title: t}` is
`{"title" => t}`. By default, in both profiles, every read and write of a
structure field goes through `HXRuby.value_field` and `HXRuby.set_field`.
These helpers accept every value that a structure type can hold: a Hash, an
object of a class with those fields, and a class or enum value. A read also
finds a Symbol key, so Ruby code can pass `{title: "x", priority: 2}` to a
generated method that takes a structure. A read of a field of `nil` returns
null, where Haxe raises.

A write or a compound write in Haxe source, through a structure type or a
`Dynamic` value, always stores the String key. If the Hash has the Symbol key
too, the write also changes that value, so Ruby code that made the Hash with
`{title: "x"}` reads the new value under `:title` and under `"title"`. Earlier
1.x releases left the old value under `:title`.

`Reflect.setField` and `setProperty` store the String key only: their name can
come from input. `Reflect.deleteField` removes the field, so it removes both
keys. The name is always the exact name: a write of `isAdmin` does not change
`:is_admin`.

A write in Haxe source to a field of null raises `NoMethodError`, as on the
interpreter. `Reflect.setField(null, name, value)` and `Reflect.setProperty`
on null do nothing, in both profiles. Haxe itself leaves the result
unspecified: the interpreter, JS, Python, and Lua raise, and C++ and Neko ignore
the write. Code that runs on 1.x can depend on the quiet answer, so 1.x keeps
it. The write is lost without an error, so test the object for null first if it
can be absent. The differential fixture `reflect_null_receiver` checks these
rules in both profiles.

A Ruby object can also stand for a structure: a Struct, a Data, an OpenStruct,
an ActiveRecord model, or an object of an extern class. Each member of such an
object is a method, so the static type of the field selects the read helper:

| Type of the field | Helper | A member of a Ruby object |
| --- | --- | --- |
| Not a function, such as `String` | `HXRuby.value_field` | Its value. The method runs. A method that every Ruby object has, such as `freeze`, is no field and gives null. |
| `Dynamic`, an abstract over `Dynamic`, or a type parameter | `HXRuby.attribute_field` | Its value if Ruby declares it as data: it has a writer (`name=`) or is a Data member. Else the method, not run. |
| A function | `HXRuby.function_field` | The function that a data member holds. Else the method, not run. |

So `options.onDone()` runs the function that a Struct keeps in `on_done`. A field
type without parameters whose result can be a function (`Void->Dynamic`,
`Void->(Int->Int)`) names the Ruby reader itself and stays the method.

A compound write (`+=`, `++`, `??=`, and the others) needs the value of its
field, so it reads with `HXRuby.value_field` for every type of the field:
`user.count += 1` on a `Dynamic` value that holds a Struct adds to its count.

A structure type that Haxe infers follows the same table as one that you write.
A lambda parameter, a function argument, or a `var x = null;` without a type
gets its structure from the members that the code uses:

```haxe
var rename = u -> u.profile.name = "x";                // inferred: `profile` runs
var renameLater = (u:Dynamic) -> u.profile.name = "x"; // Dynamic: only data is read
```

In the first line `profile` can be any method of a Ruby object, as in Ruby. So
`u -> u.destroy.name = "x"` runs `destroy`. Haxe gives an inferred type and an
inline `{profile:{name:String}}` the same form, so the compiler cannot treat them
differently. Write `:Dynamic` when a member must not run, or a `typedef` to say
which members are values.

Code that reaches into a member needs its value too. In `d.inner.name = x`,
`d.inner.name`, `d.inner.greet()`, and `d.items[0]`, where `d` is a `Dynamic`
value, `inner` and `items` read with `HXRuby.attribute_field`, at each level.
Haxe values give the same result as before. For a Ruby object:

- A member that Ruby declares as data gives its value, so the write reaches the
  inner object. A Struct member, an `attr_accessor`, a column, and an
  association of a model have a writer and are data.
- A computed method and an action are not data, and they do not run.
  `d.destroy.name = x` and `d.profile.name = x` raise `NoMethodError`. Write
  `d.profile().name = x`, or give `d` a structure type.
- The place around the last member decides how it is read, as the next section
  describes. `var m:Dynamic = d.inner.name;` keeps the method `name` of the inner
  object, and `d.inner.name()` gives the name.
- `d.name.call()` calls the method `name`.

A local keeps the plain read that its author wrote. After
`var inner:Dynamic = d.inner;`, a write to `inner.name` can find a method and
not the inner object. Such a write raises `NoMethodError`, also through
`Reflect.setField`. Earlier 1.x releases lost it without an error. A field on a
Haxe function value stays permitted, although the interpreter refuses it.

### Untyped Members As Values

`d.count` on a `Dynamic` value that holds a Ruby object can mean the method or
its value. The place where the code uses the member decides.

The code needs the value, and the read is `HXRuby.attribute_field`, when the
member is:

- an operand of an arithmetic, comparison, equality, Bool, or String operator;
- the condition of `if` or `while`, the subject of `switch` or `for`, an index,
  or a thrown value;
- stored, passed, or returned where the type is known and is no function:
  `var n:Int = d.count;`, `(d.items : Array<Int>)`, an argument of type
  `String`, a `return` in a function that gives `Int`, or an element or field of
  a literal with a known type;
- made into text by `Std.string`, `trace`, `Sys.print`, `Sys.println`,
  `StringBuf.add`, or `haxe.Json.stringify`;
- tested by `Std.isOfType`, `is`, or `Std.downcast`, or ordered by
  `Reflect.compare`; or
- the object of a `Reflect` function: `Reflect.field(d.items, "length")` is
  `d.items.length`. The member that the *name* finds stays a plain lookup,
  because a name can come from input.

The code keeps the member, and a method is not run, when the member goes to a
`Dynamic` place, a type parameter, or a function type:
`var action:Dynamic = d.save;`, `keep(d.save)`, `return d.save;` in a function
that gives `Dynamic`, and `var action:Void->Bool = d.save;`. For a function type
the read is `HXRuby.function_field`: when a data member holds a function, the
code gets that function.
`Reflect.isFunction`, `Reflect.compareMethods`, and `Type.typeof` also get the
member itself.

These cases need care:

- Only a member that Ruby declares as data gives its value (see the table).
  `d.destroy == true` does not run `destroy`. A computed method is not data
  either: `d.total == 2` is false. Write `d.total() == 2`.
- `d.count == null` is true when the member holds nil, and `d.missing == null`
  is true when there is no such member. `d.save == null` is false.
- Equality compares the value of a data member. After
  `var member:Dynamic = d.count;`, `member == d.count` compares a method with a
  value and is false. When one side has a function type, both sides stay
  functions, so `action == d.save` works.
- `d.handler(4)` calls the function that a Struct member holds; see
  [Arguments Of An Untyped Call](#arguments-of-an-untyped-call).

A Haxe value (a structure, an object, a class, an Array, a String, or null)
gives the same result with either helper. The differential fixture
`untyped_value_reads` checks that against the interpreter, and
`test/fixtures/ruby_interop/structure_objects` checks Ruby objects.

### Names Of Ruby Members

A call such as `user.greet()` uses the method. The four helpers give
the same result for Haxe values, and a method of a Haxe object stays a
function value.

A field finds the member of a Ruby object by its exact name first. When the
object has no such member, the field finds the member with the snake-case name
that the compiler gives a typed extern: `userId` is `user_id`. The same rule
applies to:

- a read, a write, a compound write, and a call through a structure type or a
  `Dynamic` value; and
- `Reflect.field`, `hasField`, and `getProperty`. `Reflect.fields` lists the
  Ruby names.

These cases need care:

- If the object has both members, the exact name wins.
- A name that starts or ends with an underscore has no snake-case form. Haxe
  code can mark a Ruby object with `__id`, and `id` does not change.
- A Hash has no second name. `{userId:Int}` does not find the key `user_id`.
- A write calls the public writer `user_id=`. If the member has no public
  writer, the write sets the instance variable `@user_id`, which an
  `attr_reader` reads. A computed Ruby method does not see that value.
- If the object has neither member, the write sets the instance variable
  `@userId`. Haxe code reads that value back. Ruby raises no error for it, so
  write a column name of a model with care, or use the typed model.
- A write to a frozen object or to a Data raises `FrozenError`.
- `Reflect.setField`, `setProperty`, and `deleteField` use the exact name only.
  Their name can come from input, and code that refuses `is_admin` must not
  miss `isAdmin`. Write `user_id`, or use a structure type. Compare names from
  input with a list of permitted names.

`-D reflaxe_ruby_string_key_structures` is opt-in for `1.x`. With it, you
promise that every structure that reaches generated code is a Hash with the
String keys of an object literal, or a value that the compiler recognizes
below. Then both profiles read and write the fields of a structure that only
an object literal can make with a Hash index: `draft["title"]` and
`draft["title"] = value`. Such a write changes the String key only. The
compiler keeps the helpers when:

- the receiver is `Dynamic`, or is a local initialized from a Dynamic value
  (`var draft:Draft = haxe.Json.parse(text)`);
- the structure has no required field;
- a class or an interface has every required field, so an object can be the
  value. A class, enum, or abstract used as a value counts by its static
  fields or constructors;
- an extern member, or a member of the Haxe or RubyHx standard library, names
  a structure with every required field, so Ruby code can make the value; or
- each required field is `hasNext` or `next`, or each is `key` or `value`.
  The hxruby runtime gives objects for an iterator and a key-value entry.

The rule compares field names only, over the whole program. With the define,
a Hash with Symbol keys reads as if its fields were absent, and a read of a
field of `nil` raises `NoMethodError`, as Haxe raises. The define trusts the
static type here as the compiler does for other types: a Dynamic value that
reaches a structure-typed parameter, field, or return value, and the result
of an unchecked `cast`, must also be a String-key Hash.

A RailsHx view reads the field of a structure-typed local in its own way. By
default the ERB is the method call `user.name`, which reads a model or another
Ruby object but not a Hash. With the define, the ERB indexes the same
structures as other code (`user["name"]`), and keeps the method call in the
cases of the list above. See
[Structure-Typed Locals](railshx-typed-views.md#structure-typed-locals).

The differential fixture `typedef_field_reads` checks both modes against the
interpreter (`npm run test:differential` and
`npm run test:differential -- -D reflaxe_ruby_string_key_structures`).
The snapshot cases `typedef_field_reads` and `typedef_field_reads_string_keys`
show the two shapes. `test/fixtures/ruby_interop/structure_keys`, run by
`npm run test:ruby-interop`, calls generated methods from Ruby with a
Symbol-key Hash and with `nil`, and checks the answer and the keys of the Hash
in each mode. The
differential fixture `structure_reads_of_objects` checks the read helpers with
Haxe objects, and `test/fixtures/ruby_interop/structure_objects` with Ruby
objects.

## Assignment Evaluation Order

Both profiles keep Ruby's order for an assignment: the target object, then the
index if there is one, then the right side, each from left to right. The
compiler adds no temporaries to change it.

Haxe does not specify this order, and its targets do not agree on it. The
table shows the order in which Haxe 4.3.7 evaluates the calls of seven
assignment shapes (2026-12-03; `mk` returns the target object, `f` returns an
`Int`, and each call logs its tag):

| Statement | Interpreter, JS, PHP | Python | Neko | Ruby, both profiles |
| --- | --- | --- | --- | --- |
| `mk("A").x = f("C", 1)` | A C | C A | A C | A C |
| `mk("A").x = mk("B").x` | A B | B A | A B | A B |
| `mk("A").x = mk("B").x + f("C", 1)` | B C A | B C A | B C A | A B C |
| `mk("A").arr[f("I", 0)] = f("V", 1)` | A I V | A I V | I A V | A I V |
| `mk("A").arr[f("I", 0)] = mk("B").x + f("C", 1)` | A I B C | A I B C | I A B C | A I B C |
| `mk("A").x += f("C", 1)` | A C | A C | A C | A C |
| `mk("A").x += mk("B").x + f("C", 1)` | A B C | A B C | A B C | A B C |

The targets evaluate the target first in every shape but one. In a field
assignment whose right side is an operator expression, the Haxe analyzer moves
the operands of that operator into temporaries ahead of the statement
(`value` and `ordered_value_list` in
`src/optimization/analyzerTexprTransformer.ml`; the generated JS is
`var tmp = mk("B").x; var tmp1 = Main.f("C",1); mk("A").x = tmp + tmp1;`). The
same right side in an element assignment or in `+=` stays after the target.
This order is a result of how the analyzer makes temporaries. It is not a rule
that a program can use on all targets: Python and Neko already differ from the
interpreter in other rows.

Ruby's order is the same in all seven rows, and it agrees with the interpreter
in six of them. To copy the seventh, the compiler would have to add
temporaries to ordinary field assignments, and the result would still differ
from Python and Neko. Thus `portable` does not follow the interpreter here.
When the order of side effects is important, assign the right side to a local
first; that code has one order on all targets.

The differential fixture `area_evalorder` checks the shapes that agree. The
fixture `area_evalorder_gaps` holds the one that differs and is listed as an
intentional difference.

## Text Of Values

Haxe does not specify the text of every value, and each Haxe target prints
some values in its own way. This target uses the text of the Haxe interpreter
(`haxe --interp`), which is also the oracle of the differential test lane.
Both profiles use it for every conversion that Haxe owns: `Std.string`, String
`+` and interpolation, `Sys.print` and `Sys.println`, `trace`, `StringBuf.add`,
`Array.toString`, `Map.toString`, the message of a thrown value, and the text of
an element inside another value. One runtime function, `HXRuby.stringify`,
holds the rule.

| Value | Haxe text (both profiles) | Ruby `to_s` or `inspect` |
| --- | --- | --- |
| Whole-number `Float` | `1`, `-0`, `1e+21` | `1.0`, `-0.0`, `1.0e+21` |
| Other `Float` | `2.5`, `1e-07`, `0.300000000000000044` | `2.5`, `1.0e-07`, `0.30000000000000004` |
| NaN and the infinities | `nan`, `infinity`, `neg_infinity` | `NaN`, `Infinity`, `-Infinity` |
| `null` | `null` | empty text |
| Anonymous structure | `{a: 1, b: x}` | `{"a" => 1, "b" => "x"}` |
| `Map` | `[a => 1, b => x]` | `{"a" => 1, "b" => "x"}` |
| `Array` | `[1,null,x]` | `[1, nil, "x"]` |
| Class or enum as a value | `Class<pack.Name>`, `Enum<pack.Name>` | `Pack::Name` |
| Object with `toString` | the result of `toString()` | `#<Pack::Name>` |
| Haxe object without `toString` | `pack.Name` | `#<Pack::Name>` |
| Function | `#fun` | `#<Proc:0x...>` |

Details of the rule:

- **Float digits.** The text is the first of 12, 15, and 18 significant digits
  that reads back as the same `Float`, in C `%g` form. A value such as
  `0.1 + 0.2` needs 18 digits and prints as `0.300000000000000044`. A reader
  that uses `Std.parseFloat` gets the same `Float` back. `haxe.Json.stringify`
  writes a finite `Float` with the same text, and NaN and the infinities as
  `null`.
- **Structure fields.** The fields print in the order in which the program set
  them. The interpreter uses the order of its own field table, so a structure
  with more than one field can print in another order there. Haxe does not
  specify the order.
- **`toString`.** A structure field named `toString` that holds a function
  gives the text of the structure, as a `toString` method does for a class.
- **Map entries.** The entries print in insertion order with `, ` between
  them, as the Haxe std maps do. The interpreter prints its native maps with
  `,` and in hash order. Haxe does not specify the order.
- **Types.** `Std.string(Main)` is `Class<Main>`. Use `Type.getClassName` or
  `Type.getEnumName` for the bare name.

Ruby keeps its own text where Ruby owns the value or the call:

- A Ruby object that has no Haxe class (an extern, a Rails model, a `Time`)
  prints with its own `to_s`. A Ruby class or module that has no Haxe name
  prints its Ruby name.
- A Haxe class without `toString` that extends a Ruby class, or includes a
  Ruby module, that defines `to_s` prints with that `to_s`: a Haxe subclass of
  `ruby.Pathname` prints its path, and a Haxe subclass of `ruby.StandardError`
  prints its message. The Haxe name replaces only Ruby's default object text
  (`#<Pack::Name:0x...>`, from `to_s` of `Object` or `Kernel`). A `to_s` that a
  Haxe class declares with `@:native("to_s")` on its `toString` does not
  count: the rename hides `toString` from `Std.string`, as on the
  interpreter, so the instance prints its Haxe name.
- A direct Ruby call prints Ruby text: `ruby.Kernel.puts(1.0)` prints `1.0`.
- An HHX template is Rails output. A template expression becomes ERB
  `<%= value %>`, and `Std.string(value)` inside a template becomes
  `value.to_s`, so a template shows `1.0` as every Rails view does. Format a
  number for display with a Rails helper or in the controller.
- A String `+` inside a template expression becomes one Ruby interpolated
  string: `"/todos/" + id` is `"/todos/#{id}"`. Ruby `String#+` would raise
  `TypeError` for an `Int`, a `Bool`, or a null operand. Interpolation gives
  the same `to_s` text as `<%= value %>`: an `Int`, a `Bool`, and a `String`
  print as in Haxe, a null operand prints as empty text (not `null`), and a
  `Float` prints as Ruby does. The `rails_literal_escaping` snapshot
  (`_expressions.html.erb`) and `npm run test:rails-literal-escaping` check
  this rule. A lambda, a nested ternary, and an inlined function in a view
  follow it too: null has no text there.
- An argument of a view-local helper runs once, before the body. When the
  argument changes a value or calls a function of the application, and the body
  does not read it exactly once, the template holds it in a local.
- An operator inside a template expression has the value of ordinary code: `/`
  gives a `Float`, a shift works on 32 bits, and `%` follows the profile (see
  [Int Arithmetic](#int-arithmetic)). A quotient of two `Int` values prints its
  Haxe text, so `total / 2` shows `5` or `3.5`, never `5.0`:
  `HXRuby.stringify(HXRuby.math_divide(total, 2))`. This is also true after
  more arithmetic (`total / 2 + 1`), in a branch of a ternary, and through a
  view-local helper. A division with a `Float` operand has the Ruby text
  (`price / 2` shows `5.0`). A `Float` column or literal keeps the Ruby
  operator. Another `Float` can hold a Ruby `Integer`, so its division is a
  `Float` division: `price / 2` is `price / 2.0`, and `price / rate` is
  `price.fdiv(rate)`. A quotient that a partial gets
  as a local is a `Float` there and prints as one. Use `Math.floor(a / b)` or
  `Std.int(a / b)` to show a whole number.
- A String or Array member inside a template expression has the Ruby of
  ordinary code: `name.toUpperCase()` is `name.upcase()`,
  `tags.contains("a")` is `tags.include?("a")`, and `csv.split(",")` is
  `HXRuby.string_split(csv, ",")`, which keeps the empty fields at the end.
  `tags.slice(0, 3)` with literal numbers stays the Ruby call, because it gives
  the same elements. An index that is not a known position has the check of
  ordinary code, so `tags[-1]` is null, not the last element. `<` and `>` on two
  Strings compare as in Haxe. On a `Dynamic` value, a member that Ruby does not have
  under its Haxe name (`toUpperCase`, `indexOf`, `contains`) is found by name at
  run time; every other call stays the direct Ruby call.
- An instance of a Haxe class, an enum value, and a `Map` have no Ruby text but
  `#<Pack::Name>`, so a template prints their Haxe text:
  `value&.then { |value| HXRuby.stringify(value) }`. A null value prints empty
  text. A Haxe `Date` has a Ruby `to_s` with its Haxe text, and a Ruby time in a
  local of type `Date` prints as Ruby does. An array, a structure, and a value
  of type `Dynamic` keep the Ruby text.
- `==` and `!=` inside a template expression follow [Equality](#equality), with
  one difference. A structure-typed local can be a Rails model, so a structure
  uses `HXRuby.dynamic_equal?`: two copies of one record are equal, and two
  object literals are not.

The generated Ruby calls `HXRuby.stringify` for each operand that is not a
`String`. The one exception is an `Int` that the compiler proves to hold a
Ruby `Integer`: Ruby `to_s` gives the same text, so the Ruby is `count.to_s`.
The type `Int` alone is not a proof. An `Int` can hold `null` (Haxe text
`null`, Ruby `to_s` empty text), and an `Int` that gets a `Dynamic` value can
hold a `Float` (see [Null And Basic Types](#null-and-basic-types)). Both
profiles prove these `Int` values:

- An integer literal. The Ruby has its text: `Std.string(42)` is `"42"`.
- `+`, `-`, `*`, `%`, `&`, `|`, `^`, `<<`, `>>`, `>>>`, unary `-` and `~`,
  `++`, `--`, and `cond ? a : b`, when each operand is proven. This is also
  true for `haxe.Int32`. `/` gives a `Float`.
- `.length` of a `String` or an `Array`.
- `Std.int`, `Math.floor`, `Math.ceil`, and `Math.round`.
- An unchecked `cast` to `Int`, `haxe.Int32`, or `Dynamic` of a proven value,
  such as the argument of the inline `ruby.Prelude.puts`. A literal there is
  its text at compile time: `ruby.Prelude.puts(7)` is `puts("7")`.
- `cond ? a : b` and parentheses whatever their own static type, when each
  branch is proven: as an argument of `Sys.println`, `cond ? 1 : 2` has the
  type `Dynamic`.
- A local whose initial value and each later write are proven, also a write
  in a closure. The counter of `for (i in 0...n)` is such a local when the
  start of the range is proven.

Parameters (an optional one too), fields, array elements, results of Haxe
functions, values that come from `Null<Int>` or `Dynamic`, a checked cast, and
an unchecked cast of a `Float` are not proven. They keep `HXRuby.stringify`.

A `String` that the compiler proves to hold a value is its own text.
`Std.string`, `Sys.print`, `Sys.println`, and `trace` use it as it is:
`Sys.println("Hi")` is `puts("Hi")`, and `Sys.println(name + "!")` is
`puts((name + "!"))`. `HXRuby.stringify` returns a Ruby String unchanged, so
the output is the same. Both profiles prove these `String` values:

- A literal, also an empty or a multi-line one.
- A concatenation (`+` and `+=`).
- The result of a `String` method, `StringTools`, `Array.join`, `Std.string`,
  `String.fromCharCode`, and `haxe.Log.formatOutput` (the text that `trace`
  prints).
- `cond ? a : b`, when each branch is proven.
- An unchecked `cast` of a proven value to `String` or `Dynamic`, such as the
  argument of the inline `ruby.Prelude.puts`.
- A local whose initial value and each later write are proven, also a write
  in a closure.

A `String` that can be null (a parameter, a field, `Null<String>`, an array or
map read, the result of a Haxe function) keeps `HXRuby.stringify`, so null
prints `null`. `s.toString()` on a `String` is Ruby `s.to_str`, which returns
the same String; a null String raises `NoMethodError`, as `toUpperCase`,
`toLowerCase`, and the text helpers behind the other `String` members do,
where the interpreter throws. Ruby `to_s` would give empty text for nil. A
method value `s.toString` is `s.method(:to_str)`. `Std.string` never gives null: a `toString` that returns null
gives the text `null`, as on the interpreter. The newline rule of
`Sys.println` does not change (see
[Text Output And Trimming](#text-output-and-trimming)).

With `-D reflaxe_ruby_single_array_stringify`, a direct call such as
`Sys.println(items.toString())` on a typed array converts the array to text
once. In `ruby_first` this emits `puts(HXRuby.stringify(items.to_ary()))`.
The `to_ary` call still fails on a null receiver. Both profiles keep the
same element text and newline rules. This also applies to direct arguments
of `Sys.print` and `Std.string`. The default output, user-defined `toString`
methods and template conversions stay unchanged.

Two conversions are different between the profiles:

- The result of an extern method whose declared return type is `Int` (not
  `Null<Int>` and not a type parameter), such as `Relation.count()`. The
  extern states the Ruby contract. `ruby_first` trusts it and emits
  `count.to_s`, as Ruby code does: a Ruby method that returns `nil` gives
  empty text. `portable` keeps `HXRuby.stringify(count)`, which gives `null`
  for `nil`, as Haxe does. Only a method result is trusted: a variable of an
  extern class is not, because a Ruby attribute is often `nil` until it is
  set.
- `Array.join` on an `Array<String>`, `Array<Int>`, or `Array<Bool>`: Ruby
  `Array#join` gives the Haxe text for each element that holds a value, so
  `ruby_first` emits `array.join(separator)`. An array that is read from an
  untyped value (`var o:{ids:Array<Int>} = Json.parse(text)`) can hold `1.0`
  and uses `HXRuby.array_join`. A null element is the one
  difference: Ruby joins it as empty text (`[null, "a"].join("-")` is `-a`),
  and Haxe joins it as `null` (`null-a`). `portable` emits
  `HXRuby.array_join(array, separator)` and gives the Haxe text.
- `Array.join` on every other element type (`Float`, a structure, an enum, a
  class, `Dynamic`, a type parameter) emits `HXRuby.array_join` in both
  profiles, because Ruby would join `1.0` or inspect text.

The differential fixtures `float_to_string`, `area_num_gaps`,
`anon_to_string`, `area_map_gaps`, `std_string_values`, and
`std_string_class_instances` check the Haxe text against the interpreter in
both profiles. `int_text_proof` checks the text of proven and unproven
`Int` values in both profiles, and `println_string_text` does the same for
`String` values. `string_to_string` checks `String.toString`, also on null.
`array_join_null_profile` checks the
`Array.join` difference, and `int_text_extern_profile` checks the extern
difference.

## Why There Is No `metal` Profile

Rust and Go use `metal` because those targets have a meaningful native-performance contract: typed native surfaces, stricter fallback policy, runtime minimization, and measurable hot-path lowering.

Ruby does not have the same profile axis. Ruby performance is mostly shaped by VM/JIT behavior, allocation patterns, dynamic dispatch, gems/C extensions, database/framework IO, and generated code shape. Those concerns should be controlled by optimizer/runtime defines, not by a third semantic profile.

Do not add a public `metal` profile unless all of these are true:

- It changes compiler or runtime behavior in a way that cannot be represented by `portable`, `ruby_first`, or an optimizer define.
- It has automated tests.
- It has public documentation and "choose this when..." guidance.
- It has a measurable performance or boundary contract.
- It does not duplicate the Ruby-first `ruby_first` contract.

If a future third contract is justified, prefer a Ruby-specific name such as `native` or `rails` over `metal`. Until then, keep performance policy orthogonal with explicit defines.

## Examples

### Portable domain module

This module is portable because it uses Haxe stdlib/domain types and no Ruby/Rails-specific APIs:

```haxe
package shared;

typedef SlugInput = {
  title:String
};

class SlugRules {
  public static function normalize(input:SlugInput):String {
    var value = StringTools.trim(input.title).toLowerCase();
    return StringTools.replace(value, " ", "-");
  }
}
```

Expected Ruby tendency:

- Use ordinary Ruby methods and strings where behavior matches Haxe.
- Keep Haxe-compatible lowering/runtime helpers where Ruby behavior would drift.
- Avoid accidental `ruby.*`, `rails.*`, or raw `__ruby__` dependencies in shared code.

### Ruby/Rails-first edge

This module is Ruby/Rails-first because it intentionally models Rails-owned APIs and layout:

```haxe
package controllers;

import rails.action_controller.Base;
import rails.action_controller.Params;
import shared.SlugRules;

@:native("TodosController")
class TodosController extends Base {
  public function create(params:Params):Void {
    var permitted = params.requirePermit("todo", ["title"]);
    var slug = SlugRules.normalize({ title: permitted.getString("title") });
    redirectTo("/todos/" + slug);
  }
}
```

Expected Ruby tendency:

- Use Rails-friendly constants, paths, params helpers, and method names.
- Call portable domain helpers at the boundary.
- Avoid forcing the whole app into either profile globally.

### Mixed project layout

Recommended layout for many apps:

```text
src_haxe/
  shared/       # portable stdlib-first domain logic
  models/       # Rails-first ActiveRecord surfaces
  controllers/  # Rails-first ActionController surfaces
  interop/      # typed externs to existing Ruby/gems
```

The default `ruby_first` contract is usually the right fit for Rails apps:

```hxml
-D ruby_output=.
-D reflaxe_runtime
-D reflaxe_ruby_rails
-D reflaxe_ruby_profile=ruby_first
```

`ruby_output` is the Rails app root. The compiler writes Rails classes to
`app/models`, `app/controllers` and the other Rails directories, and other
Haxe classes to `app/lib/railshx/generated`.

Use `portable` intentionally for shared-library and std-parity builds:

```hxml
-D ruby_output=out/ruby
-D reflaxe_runtime
-D reflaxe_ruby_profile=portable
```

## Output Namespace Is Orthogonal

`reflaxe_ruby_namespace_root=<Module>` and `reflaxe_ruby_prune_type_shells`
change where pure Ruby output declares its constants and which empty type
shells it writes. `reflaxe_ruby_prune_reflection_metadata` leaves out the
class reflection metadata that no reachable code reads. They apply to both
profiles in the same way and do not change profile semantics. See
[Output Namespace](getting-started.md#output-namespace) and
[Reflection Metadata](getting-started.md#reflection-metadata).

## Optimization Is Orthogonal

Future optimization knobs should not silently change profile semantics.

Examples of acceptable future defines:

```bash
-D reflaxe_ruby_opt=yjit_friendly
-D ruby_frozen_string_literals
-D ruby_allocation_low
```

These should be documented as optimization or runtime-planning choices, not as profile replacements.

## Admission Rule

Do not add or keep a profile unless it has:

- a real behavior difference,
- automated coverage,
- public docs,
- clear audience guidance,
- migration behavior for conflicts or deprecations.

A profile that only changes the name of an existing behavior adds cognitive load without improving the compiler.
