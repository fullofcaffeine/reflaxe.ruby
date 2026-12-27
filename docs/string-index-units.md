# String positions count code points

**Decision:** on the Ruby target, every Haxe `String` position and length
counts Unicode code points. The rule is the same in the `ruby_first` and
`portable` profiles. The compiler, the std overrides in `std/ruby/_std`, and
the `HXRuby` runtime own this rule.

## The problem

A Haxe program reads a string by position:

```haxe
var at = text.indexOf("b");
var found = text.substr(at, 1);
```

This works only when `length`, `charAt`, `charCodeAt`, `substr`, `substring`,
`indexOf`, `lastIndexOf`, and the iterators all count the same unit. Text has
three units that a target can choose:

| Unit | What it is | `"é"` | `"😀"` (U+1F600) |
| --- | --- | --- | --- |
| Byte | One UTF-8 byte | 2 | 4 |
| UTF-16 code unit | One 16-bit unit; a code point above U+FFFF takes two | 1 | 2 |
| Code point | One Unicode number | 1 | 1 |

Before this decision the Ruby target mixed two of them. `length`, `charAt`,
`indexOf`, `lastIndexOf`, `substring`, and `split("")` used Ruby methods, which
count code points. `charCodeAt`, `substr`, `StringTools.fastCodeAt`, `lpad`,
`rpad`, the `StringTools` iterators, and the `<` family counted UTF-16 code
units in runtime helpers. For `"a😀b"`:

| Call | Before | Now |
| --- | --- | --- |
| `s.substr(s.indexOf("b"), 1)` | `"😀"` | `"b"` |
| `s.charCodeAt(2)` | `56832` (half of the emoji) | `98` |
| `s.substr(2)` | `"😀b"` | `"b"` |
| `StringTools.lpad(s, " ", 6).length` | `5` | `6` |
| `(s : UnicodeString).length` | `2` | `3` |
| `[for (c in new StringIteratorUnicode(s)) c]` | `[97, 128512]` | `[97, 128512, 98]` |

Review rows COR-15, RT-8, and SIB-2 of
[`docs/reviews/2026-11-29-full-review.md`](reviews/2026-11-29-full-review.md)
record the defect.

## Evidence: what Haxe does

Haxe does not fix one unit for all targets. The
[Haxe manual](https://haxe.org/manual/std-String-encoding.html) lists the
internal encoding of each target. JavaScript, Java, C#, and HashLink count
UTF-16 code units. Eval (the interpreter) and Python count code points.

The interpreter (Haxe 4.3.7, `haxe -main Main --interp`) counts code points.
These results were measured for `e = "a😀b"`:

| Expression | Interpreter |
| --- | --- |
| `e.length` | `3` |
| `e.charAt(1)`, `e.charAt(2)` | `😀`, `b` |
| `e.charCodeAt(1)`, `e.charCodeAt(2)`, `e.charCodeAt(3)` | `128512`, `98`, `null` |
| `e.substr(1, 1)`, `e.substr(2)`, `e.substr(-2, 1)` | `😀`, `b`, `😀` |
| `e.substring(1, 2)`, `e.substring(2)` | `😀`, `b` |
| `e.indexOf("b")`, `e.lastIndexOf("b")` | `2`, `2` |
| `e.split("")` | `[a,😀,b]` |
| `StringTools.fastCodeAt(e, 1)` | `128512` |
| `StringTools.lpad(e, " ", 6).length` | `6` |
| `StringBuf`: `add(e)`, `addChar(0x1F600)`, `addSub(e, 1, 1)`, `addSub(e, 2)` | `a😀b😀😀b`, `length` 6 |
| `String.fromCharCode(0x1F600).length` | `1` |
| `haxe.Utf8.length(e)`, `haxe.Utf8.charCodeAt(e, 1)` | `3`, `128512` |
| `StringIterator`, `StringKeyValueIterator`, `StringIteratorUnicode` | `97, 128512, 98` at keys `0, 1, 2` |
| `(e : UnicodeString).length` | `3` |
| `"😀" < "￿"` | `false` (code point order) |
| `~/b/` on `e`: `matchedPos()` | `{pos: 2, len: 1}` |
| `haxe.io.Bytes.ofString(e).length` | `6` (UTF-8 bytes; bytes are not positions) |

The differential fixture `test/differential/string_index_units` runs these
calls, and more, on the interpreter and on both Ruby profiles on every CI run.

## Why code points

- **The oracle agrees.** The interpreter is the reference of the differential
  lane, and it runs macros. The same code gives the same positions at compile
  time and at run time.
- **Ruby agrees.** `String#length`, `#[]`, `#index`, `#rindex`, `#ord`,
  `#codepoints`, `#each_char`, `MatchData#begin`, and `<=>` on UTF-8 text all
  work in code points. Generated code and hand-written Ruby therefore see the
  same positions, and a position that crosses a `ruby.*` facade needs no
  conversion.
- **Rails agrees.** `validates :title, length: {maximum: 80}`, `truncate`, and
  the `varchar(n)` limit of PostgreSQL, SQLite, and MySQL `utf8mb4` count
  characters, not UTF-16 code units.
- **It is the cheapest rule.** The helpers are now a few lines around Ruby
  methods that run in C. The UTF-16 rule needed a walk in Ruby code for every
  string with a character above U+FFFF, and a per-String cache to avoid that
  walk for other strings.
- **A position never splits a character.** With UTF-16 code units,
  `charCodeAt` can return half of a surrogate pair, and a Ruby UTF-8 String
  cannot hold that half: `String.fromCharCode(0xD83D)` is not valid Ruby text.

What the decision costs:

- Haxe code that is shared with a UTF-16 target (JavaScript in the browser,
  Java, C#, HashLink) sees a different `length` for text with characters above
  U+FFFF: `"😀".length` is 1 here and 2 there. This is the Haxe contract for
  each target, and it is the same difference that the interpreter and the
  Python target have. See "When a program needs UTF-16 code units".
- Ruby finds character `i` of a non-ASCII UTF-8 String by counting from its
  start, so one read by position is not constant time. The compiler lowers the
  usual character loop, `for (i in 0...s.length)`, to `s.each_char`, which is
  linear; other reads by position on long non-ASCII text are not. See
  "Performance".

Bytes and grapheme clusters were not candidates. A byte position can split a
character. A grapheme (`"🇧🇷"` is one, with two code points) has no single
character code, and no Haxe target uses it.

## Why one rule for both profiles

A profile selects a semantic contract where Ruby and Haxe disagree
([`docs/profiles.md`](profiles.md)). Here they do not disagree: the Ruby
convention (`ruby_first`) and the Haxe interpreter (`portable`) both count code
points. A second unit in one profile would bring back the mixed positions at
every boundary between profile-neutral library code and application code.

## The rules for each API

All positions and lengths below are in code points.

| Haxe | Generated Ruby | Rule |
| --- | --- | --- |
| `s.length` | `s.length` | Native. |
| `s.charAt(i)` | `HXRuby.string_char_at(s, i)` | `s[i]`; `""` for a negative or out-of-range position. |
| `s.charCodeAt(i)` | `HXRuby.string_char_code_at(s, i)` | `s[i].ord`; `nil` for a negative or out-of-range position. |
| `s.substr(pos, len)` | `HXRuby.string_substr(s, pos, len)` | A negative `pos` counts from the end. A negative `len` ends that many characters before the end. |
| `s.substring(a, b)` | `HXRuby.string_substring(s, a, b)` | Negative values are 0; the two positions are swapped when `a > b`. |
| `s.indexOf(v, from)` | `HXRuby.string_index_of(s, v, from)` | `-1` when not found. An empty `v` gives `from`, at most `s.length`. A negative `from` counts from the end, as on the interpreter (Haxe leaves it unspecified). |
| `s.lastIndexOf(v, from)` | `HXRuby.string_last_index_of(s, v, from)` | `-1` when not found. A negative `from` gives `-1`, or `0` for an empty `v`, as on the interpreter. |
| `s.split(d)` | `HXRuby.string_split(s, d)` | `split("")` gives one field for each code point. Empty fields are kept. |
| `a < b`, `<=`, `>`, `>=` | `HXRuby.string_compare(a, b) < 0` | Code point order, which is Ruby `<=>`. `Reflect.compare` and `Array.sort` use the same order. A comparison with `null` on one side is false (see below). |
| `String.fromCharCode(c)` | `c.chr(Encoding::UTF_8)` | One code point, also above U+FFFF. |
| `StringTools.fastCodeAt(s, i)`, `unsafeCodeAt` | `HXRuby.string_tools_fast_code_at(s, i)` | As `charCodeAt`; `0` outside the string (Haxe leaves it unspecified), and `StringTools.isEof(0)` is true. |
| `StringTools.isSpace(s, i)` | `HXRuby.string_tools_is_space(s, i)` | Reads the code at position `i`; `false` outside the string. |
| `StringTools.lpad`, `rpad` | `HXRuby.string_tools_lpad`, `_rpad` | Adds the whole pad text until `length` is reached. An empty pad text gives the text back. |
| `StringTools.iterator(s)` | `HXRuby.native_iterator(s.codepoints)` | One code for each code point. |
| `StringTools.keyValueIterator(s)` | `HXRuby.key_value_iterator(s.codepoints)` | Keys are positions. |
| `StringBuf.length`, `addSub` | `String#length`, `substr` | `length` equals `toString().length`. |
| `haxe.Utf8` | `String` members | `length`, `charCodeAt`, `sub`, and `iter` use the `String` rules. |
| `haxe.iterators.StringIterator`, `StringKeyValueIterator` | upstream code | They read `length` and `fastCodeAt`, so they follow the rule. |
| `UnicodeString`, `StringIteratorUnicode`, `StringKeyValueIteratorUnicode` | upstream code; `length` is `s.length` | See the next section. |
| `EReg.matchedPos`, `matchedLeft`, `matchedRight`, `matchSub` | `MatchData` | Positions are valid for `substr`. |
| `haxe.io.Bytes.ofString(s).length` | bytes | UTF-8 bytes. A byte offset is not a String position. |

The helpers stay because Ruby and Haxe differ on negative and out-of-range
positions (`"abc"[-1]` is `"c"` in Ruby and `""` for `charAt`), on an empty
search text, and on the `split` rules, not because of the unit. A function
value such as `var f = StringTools.fastCodeAt` calls the same helper as a
direct call.

A null receiver raises `NoMethodError` in both profiles, as the interpreter
throws and as `toUpperCase` (`upcase`) does. Each helper of `charAt`,
`charCodeAt`, `indexOf`, `lastIndexOf`, `split`, `substr`, and `substring`
reads its receiver with Ruby `to_str` before it looks at a position, which
for a String is the same method as `to_s` and returns the receiver. Ruby
`to_s` would read nil as empty text. `StringTools.isSpace` and `fastCodeAt`
read through the `charCodeAt` helper, so they fail too. The differential
fixture `null_core_receivers` checks the null receivers.

`StringTools.lpad` and `rpad` follow the Haxe code of `StringTools` in both
profiles. They read the length of the pad text first, so a null pad text
raises `NoMethodError`, and an empty pad text gives the text back, also a null
one. `lpad` then reads the length of the text, so a null text raises. `rpad`
adds the text to a `StringBuf`, which adds null as `null`:
`StringTools.rpad(null, "*", 6)` is `"null**"`. A method value such as
`var pad = StringTools.lpad` calls the same helper as a direct call. The
differential fixture `null_string_pad` checks the calls and the values.

An ordered comparison with `null` follows the interpreter in both profiles.
The interpreter finds `null` and any other value unordered, so each of `<`,
`<=`, `>`, and `>=` is false when one side is `null`: `null < "a"` and
`null <= ""` are false. For two nulls, `<=` and `>=` are true. `string_compare`
gives NaN when one side is nil, and each ordered operator with NaN is false.
Two values that Ruby `<=>` orders keep that order, so two Ints behind a String
type compare as numbers, as on the interpreter; other values, such as a Symbol
from Ruby code, compare as their text. `Reflect.compare` gives `-1` when one
side is `null`, whichever side it is, as on the interpreter, and `0` for two
nulls. Haxe leaves both results unspecified. The differential fixture
`null_compare` checks them.

In a loop `for (i in 0...s.length)` over a local `s`, the reads `s.charAt(i)`,
`s.substr(i, 1)`, `s.charCodeAt(i)`, and `StringTools.fastCodeAt(s, i)` do not
call a helper: the loop becomes `s.each_char do |char|` and each read is `char`
or `char.ord`. `i` is always in range there, so the helper rules for other
positions do not apply. See "Performance".

### The `utf16` define

Haxe defines `utf16` and `target.utf16` for every custom target, and a macro
cannot remove a define. The upstream `UnicodeString`, `StringIteratorUnicode`,
and `StringKeyValueIteratorUnicode` therefore compile their UTF-16 branches.
Those branches read each code through the private
`StringTools.utf16CodePointAt` and skip one more position after a code that is
at least `StringTools.MIN_SURROGATE_CODE_POINT`.

`std/ruby/_std/StringTools.hx` makes those branches follow the rule:
`utf16CodePointAt` returns the code point at the position, and
`MIN_SURROGATE_CODE_POINT` is `0x110000`, one past the last Unicode code point,
so no position is skipped. Do not write application code that tests
`#if utf16` to learn the unit of this target; the unit is the code point.

## When a program needs UTF-16 code units

Some limits are defined in UTF-16 code units: the HTML `maxlength` attribute, a
JavaScript `String.length` check in the browser, and some external APIs. Code
that is shared between Ruby and JavaScript and must agree on such a limit
counts the units explicitly:

```haxe
static function utf16Length(value:String):Int {
	var length = 0;
	for (code in StringTools.iterator(value)) {
		length += code > 0xFFFF ? 2 : 1;
	}
	return length;
}
```

`StringTools.iterator` gives one code for each position on each target. On
JavaScript the two halves of a surrogate pair arrive one after the other, and
each is at most `0xFFFF`. On Ruby one code above `0xFFFF` arrives. The function
returns the UTF-16 length on both. `examples/shared_domain` uses it for its
title limit, and `npm run test:full-stack-shared-behavior` compares the two
targets.

## Differences from the interpreter that stay

### Case mapping

`toUpperCase` and `toLowerCase` compile to Ruby `upcase` and `downcase` in both
profiles. Ruby uses the Unicode full case mapping, as JavaScript does:
`"ß".toUpperCase()` is `"SS"`, and the length changes. The interpreter maps one
character to one character with its own table (`"ß"` stays `"ß"`, and `"ǆ"`
gives the title-case `"ǅ"`). Haxe specifies no table, the interpreter table is
not the Unicode simple mapping, and Ruby has no simple-mapping mode, so both
profiles keep the Ruby result on purpose. The differential fixture
`string_case_mapping` records this as an intentional difference.

### Half of a surrogate pair

A Ruby UTF-8 String cannot hold a code from `0xD800` to `0xDFFF`.
`String.fromCharCode(0xD83D)` raises `RangeError` here. On the interpreter it
gives a String of length 1. Build a character above U+FFFF from its code point
(`String.fromCharCode(0x1F600)`), not from two halves.

### Text that is not valid UTF-8

A binary Ruby String (for example bytes that a `ruby.*` facade returns) counts
one position for each byte. A String that is tagged UTF-8 but holds invalid
bytes raises `ArgumentError` from `charCodeAt`, as Ruby `String#ord` does.

## Performance

The UTF-16 helpers and the per-String cache
(`STRING_UNIT_CACHE`, `string_units_match_characters?`, `string_utf16_units`,
`string_utf16_key_value_units`) are removed. The runtime keeps no state for a
String, so the old contract for hand-written Ruby callers (do not change a
cached String in place) is gone too.

CPU time on one machine (Apple silicon, Ruby 3.4), best of 5 runs, for calls
to the runtime helpers in the loops
`while (i < s.length) total += s.charCodeAt(i++)` and the same loop with
`s.substr(i, 1)`:

| Input | `charCodeAt` before | `charCodeAt` now | `substr` before | `substr` now |
| --- | --- | --- | --- | --- |
| 100,000 ASCII characters | 13.8 ms | 12.9 ms | 41.3 ms | 26.8 ms |
| 20,000 times `é` | 73.7 ms | 63.6 ms | 136.4 ms | 115.0 ms |
| 2,000 characters, every tenth is `😀` | 279.9 ms | 1.0 ms | 1213.4 ms | 1.6 ms |

600,000 calls on a short string (`charCodeAt`, `substr`, and `indexOf`,
200,000 each) took 153 ms before and 136 ms now for `"hello world"`, and
1156 ms before and 163 ms now for `"a😀b héllo"`.

- ASCII text is read by byte, in constant time for each call, as before.
- Text with a character above U+FFFF was walked in Ruby code on every call. It
  now takes the same C path as other non-ASCII text.
- One read by position on non-ASCII text is not constant time: Ruby counts
  characters from the start of a UTF-8 String for each `s[i]`.

### Character loops

A loop that reads every character by position therefore took time in
proportion to the square of the length of non-ASCII text. The compiler now
lowers the usual shape to one pass of `each_char`
(`src/reflaxe/ruby/compiler/RubyStringLoopLowering.hx`):

```haxe
for (i in 0...text.length) {
	total += text.charCodeAt(i);
}
```

```ruby
text.each_char do |char|
  total = (total + char.ord)
end
```

`s.charAt(i)` and `s.substr(i, 1)` become `char`; `s.charCodeAt(i)` and
`StringTools.fastCodeAt(s, i)` (also `unsafeCodeAt`) become `char.ord`. A body
that also reads `i` gets `each_char.with_index do |char, i|`, and a body that
starts with `var c = s.charAt(i)` names the parameter `c`. The loop keeps its
`while` form, and its reads keep the helpers, when the body assigns `s` or `i`,
when a closure captures `s`, when the loop does not start at 0, or when the body
has no such read. The results are the same in both forms, also for text that
is not valid UTF-8: `each_char` yields what `s[i]` gives at each position, and
`ord` raises at the same read. `RubyStringLoopLowering` lists the conditions.

CPU time on the same machine, best of 5 runs, for
`for (i in 0...s.length) total += s.charCodeAt(i)` (the `charAt` and
`fastCodeAt` loops have the same curve):

| Input | 10,000 characters before | now | 100,000 characters before | now |
| --- | --- | --- | --- | --- |
| ASCII (`ab`) | 1.35 ms | 0.90 ms | 13.4 ms | 10.4 ms |
| Two-byte characters (`éя`) | 17.7 ms | 1.04 ms | 1631 ms | 10.6 ms |
| Every second character is `😀` | 25.4 ms | 1.01 ms | 2274 ms | 10.3 ms |

Ten times the text took 92 times as long before for non-ASCII text, and takes
10 times as long now. The `charAt` loop on ASCII text went from 25.5 ms to
14.7 ms for 100,000 characters, because `each_char` replaces one helper call
for each character.

Other reads by position on long non-ASCII text, such as a parser that keeps
its own position, still count from the start of the String. The runtime has no
index or cache for them, on purpose. A Ruby String can change in place, and
Ruby has no cheap way to see that it changed, so a cache keyed on the String
would bring back the rule "do not change a cached String in place" that this
decision removed. Generated Strings are not frozen, so a cache of frozen
Strings only would rarely apply. A shared cache would also need care with the
threads of a Rails server and would keep the last String and its index alive.

### A parser of long text

When a parser keeps its own position and the text can be long, read the codes once
and let the parser use the Array:

```haxe
var codes = [for (i in 0...text.length) StringTools.fastCodeAt(text, i)];
var pos = 0;
while (pos < codes.length) {
	var code = codes[pos++];
	// ...
}
```

```ruby
text.each_char { |char| g.push(char.ord) }
```

The position means the same as in the String, and each read takes constant time. For
60,000 characters with some `é`, a loop over the text took about 2600 ms and this
form about 11 ms. For short or ASCII text, `text.charCodeAt(pos)` is as good.

`npm run test:runtime-scaling` limits the growth of the character loops, of a
loop that reads by position through the helpers, and of this form.

## Tests

- `test/differential/string_index_units`: every API in the table above, on a
  string with a character above U+FFFF, against the interpreter, in both
  profiles. `string_utf16_code_units` and `area_str_gaps` (the two fixtures
  from the review) now match and are no longer listed as known differences.
- `test/differential/string_case_mapping`: the intentional case-mapping
  difference.
- `test/differential/null_core_receivers`, `null_string_pad`, and
  `null_compare`: a null String as a receiver, as the text or the pad text of
  `lpad` and `rpad`, and in a comparison, against the interpreter, in both
  profiles.
- `test/runtime/hxruby_test.rb`: the runtime helpers against a plain code
  point walk for ASCII, Basic Multilingual Plane, and other text, at negative
  and out-of-range positions; and that all helpers agree on one position.
- `test/differential/string_char_loop_block_form`: the character loops that
  become `each_char`, and the nearby loops that keep the `while` form, on
  ASCII, Basic Multilingual Plane, other, combining, and empty text.
- `test/runtime/hxruby_test.rb`: `each_char` yields what the helpers read at
  each position, also for binary text and text that is not valid UTF-8.
- `test/runtime_scaling`: growth of character loops and `StringBuf` appends.
- `examples/shared_domain`: the explicit UTF-16 count, equal on Ruby and
  JavaScript.
