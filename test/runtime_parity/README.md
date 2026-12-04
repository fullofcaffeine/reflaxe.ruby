# Runtime parity with the Haxe interpreter

`src_haxe/Main.hx` is one Haxe program. `npm run test:runtime-parity` runs it
with `haxe --interp` and as Ruby compiled with the `ruby_first` and the
`portable` profile. Each output must equal `expected.stdout`.

The interpreter is the oracle. `expected.stdout` is its committed output, so a
review shows when the oracle itself changes. To refresh it after a deliberate
fixture change:

```bash
cd test/runtime_parity/src_haxe && haxe -main Main --interp > ../expected.stdout
```

## Defects this fixture keeps fixed

| Section in `Main.hx` | Defect before the fix |
| --- | --- |
| `characterAccess` | `charAt`, `charCodeAt` and `substr` walked the string from its start on each call. The fast paths must return the same values. |
| `stringBuffer` | `StringBuf` lowered to `b = (b + x)`. It is now one mutable Ruby String; an earlier `toString()` result must not change after a later append. |
| `regexSplitAndMap` | `EReg.split` and `EReg.map` were rewritten as one linear scan. Empty matches lost characters in `split` and ran the `map` callback one extra time at the end of the string. |
| `stringSplit` | `"a b  c".split(" ")` used Ruby's whitespace mode and returned `["a", "b", "c"]`. `"".split(",")` returned `[]`. |
| `numbers` | `Math.pow(2, -1)` returned the Rational `1/2`. `Math.sin(1e-13)` returned `0.0`. `Std.int(Math.NaN)` raised `FloatDomainError`. |
| `sysFunctionValues` | `Sys.println` and the other `Sys` functions did nothing when used as function values. `Sys.sleep`, `Sys.command` and `Sys.environment` did nothing at all. |

## Cases that are left out, and where they are tested instead

- **Characters outside the Basic Multilingual Plane (for example emoji).** Every
  String position counts code points, as on the interpreter
  (`docs/string-index-units.md`). The differential fixture
  `test/differential/string_index_units` compares such strings with the
  interpreter, and `test/runtime/hxruby_test.rb` checks the runtime helpers
  against a plain code point walk.
- **`EReg.split` with an empty match where targets disagree.** The interpreter
  loses the last character of `~//g.split("ab")` and adds empty fields around
  `~/(?=n)/g.split("banana")`. `std/ruby/_std/EReg.hx` documents the Ruby rule;
  `test/unitstd_ruby/src_haxe/unitstd_ruby/ERegSemantics.hx` asserts it.
- **`^` and `$` on text with several lines.** Ruby anchors match at each line;
  the interpreter needs the `m` flag for that. This is a regex dialect
  difference that this fixture does not cover.
- **`Std.int(Math.POSITIVE_INFINITY)`.** The interpreter returns 0 on x86-64 and
  -1 on arm64. Ruby returns 0; `StdNumericParsing.hx` in the unitstd lane
  asserts it.
- **Printed floats.** `Sys.println(8.0)` prints `8` on the interpreter and
  `8.0` on Ruby. The fixture compares floats and prints the Boolean result.
