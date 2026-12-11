# Interpreter-versus-Ruby differential fixtures

Each directory here holds one small Haxe program. `npm run test:differential`
runs every program two ways and compares the results:

1. On the Haxe interpreter (`haxe -main Main --interp`). This is the oracle.
2. Compiled to Ruby by this compiler, once for each profile (`ruby_first` and
   `portable`), then run with `ruby run.rb`.

The standard output and the exit status must be the same, byte for byte. When
the interpreter stops on an uncaught exception, Ruby must also stop on an
uncaught exception with the same message (the first line of Ruby's stderr).

A compiler bug can produce Ruby that loads without an error and still computes
a wrong value. Snapshot tests compare generated text, so they accept such code.
This lane finds it.

## Run it

```bash
npm run test:differential                               # all fixtures, 3 at a time
npm run test:differential -- --fixture loop_do_while    # one fixture (repeatable)
npm run test:differential -- --jobs 6 --verbose
npm run test:differential -- -D reflaxe_ruby_namespace_root=Hx -D reflaxe_ruby_prune_type_shells
npm run test:differential -- -D reflaxe_ruby_prune_reflection_metadata
```

`-D NAME` or `-D NAME=VALUE` (repeatable) adds a define to the Ruby compiles
only. The oracle does not change, so the run proves that an opt-in output
shape keeps the behavior of every fixture. CI runs the lane without defines.

| Setting | Default | Meaning |
| --- | --- | --- |
| `--jobs N` or `DIFFERENTIAL_JOBS` | 3 | Number of fixtures that run at the same time. |
| `DIFFERENTIAL_RUN_TIMEOUT_MS` | 30000 | Limit for each interpreter run and each Ruby run. |
| `DIFFERENTIAL_COMPILE_TIMEOUT_MS` | 300000 | Limit for each Haxe-to-Ruby compile. |
| `HAXE_BIN`, `RUBY_BIN` | `haxe`, `ruby` | Programs to use. |
| `--verbose` | off | Also print matching fixtures and the details of listed differences. |

The lane uses only the vendored Reflaxe in `vendor/reflaxe/src`. All output goes
to `test/.generated/differential/<fixture>/`: `oracle.out`, and for each profile
the generated Ruby (`out/`), `compile.log`, `ruby.out`, and `ruby.stderr`.

Each fixture and profile gets one status:

| Status | Meaning |
| --- | --- |
| `MATCH` | Same stdout and exit status as the interpreter. |
| `DIFF` | The Ruby program ran, but its stdout or exit status is different. |
| `COMPILE-FAIL` | The Haxe-to-Ruby compile failed or did not write `run.rb`. |
| `TIMEOUT` | The compile or the Ruby run was longer than its limit. |
| `ORACLE-FAIL` | The interpreter could not compile the fixture, or it timed out. Correct the fixture. |

For each unexpected result, the lane prints the diff, the compiler output, and
the Ruby stderr.

Exit status: 0 for a pass, 1 for a failure, 2 for a usage or setup error.

## Known differences are shrink-only

[`known-differences.json`](known-differences.json) lists each fixture and
profile that does not match today. The lane fails in these cases:

- A fixture and profile differs, and it is not in the list.
- A fixture and profile is in the list, but it now matches. Remove the profile
  from the entry (or remove the entry) in the same change that corrects the
  bug. This rule keeps the list from hiding a correction that later regresses.
- A fixture and profile is in the list with one status, but has a different one
  (for example, the list says `DIFF` and the compile now fails).
- An entry names a fixture or a profile that does not exist.

Thus the list can only become shorter, unless a new fixture shows a bug that is
already in the compiler. Do not add an entry to make a regression pass.

An entry has these fields:

```json
{
  "fixture": "loop_do_while",
  "profiles": ["ruby_first", "portable"],
  "status": "DIFF",
  "reason": "One line that says what is wrong.",
  "bead": "TBD"
}
```

`status` is `DIFF`, `COMPILE-FAIL`, or `TIMEOUT`. `bead` is the tracker id of the
bug (`"TBD"` until one is assigned).

### Intentional differences

A profile can differ from Haxe on purpose. For example, `ruby_first` keeps
Ruby's floor modulo for `%`. Such an entry is not a bug. It has
`"intentional": true` and a `doc` field in place of `bead`. `doc` is the path
of the document that states the contract, and the file must exist:

```json
{
  "fixture": "int_modulo_sign",
  "profiles": ["ruby_first"],
  "status": "DIFF",
  "intentional": true,
  "doc": "docs/profiles.md#ruby_first",
  "reason": "ruby_first keeps Ruby's floor modulo for %."
}
```

The summary line counts known bugs and intentional differences separately. The
shrink-only rule applies to both: if an intentional difference goes away, remove
its entry.

The list does not record the wrong output. Ruby error text is different between
Ruby 3.3, 3.4, and 4.0, so a recorded output would fail on a part of the CI
matrix. The result is that a listed fixture gives no protection until it is
corrected. For this reason, keep each listed fixture small.

## Add a fixture

1. Make `test/differential/<name>/Main.hx` with `class Main` and
   `static function main()`. Other `.hx` files in the directory are on the class
   path. Use a name that says what the program checks.
2. Start the file with a short comment that says what the fixture checks.
3. Print each result with `Sys.println`. The lane compares only stdout and the
   exit status.
4. Check one behavior in one fixture. If one case can stop the program, the
   lines after it are not checked. Put such a case in its own fixture, or call
   each case through a helper that catches the exception and prints a fixed
   line.
5. Run `npm run format:haxe`. The format check includes this directory.
6. Run `npm run test:differential -- --fixture <name>`.
7. If the fixture shows a compiler bug, add it to `known-differences.json` with
   an accurate one-line reason. If possible, put the cases that match in one
   fixture and the cases that differ in a different one. Then the cases that
   match are protected immediately.

Rules for the program:

- Make the output the same on each run. Do not print object addresses, times,
  random numbers, absolute paths, or the text of a Ruby error.
- Do not use loop bounds that are compile-time constants. Haxe unrolls such
  loops, and the loop construct is not checked. Get the bound from a function
  call or from an array.
- Pass values through a function when you check arithmetic. Haxe folds constant
  expressions at compile time.
- Do not use `Dynamic` or `cast` unless they are the behavior that the fixture
  checks. Some of the ported review programs use a `p(v:Dynamic)` print helper
  and `catch (e:Dynamic)`. They are kept as written because they are the exact
  shapes that showed the bugs.
- Do not read input, the network, or files outside the fixture.

## Oracle caveats

The interpreter is one Haxe target. It is not the Haxe specification. A
difference is a compiler bug only where Haxe defines the behavior. Be careful
with these areas:

- **Float text.** The interpreter prints `1.0` as `1`, `0.1 + 0.2` as
  `0.300000000000000044`, and NaN as `nan`. The digits and the names are
  specific to each Haxe target. This compiler prints the text of the
  interpreter in both profiles (see the Text Of Values section of
  `docs/profiles.md`), so a fixture can print a Float.
- **Int width.** The interpreter wraps `Int` at 32 bits. This compiler does not
  wrap ordinary `Int` (see `int_overflow_wrap` and the Int Arithmetic section of
  `docs/profiles.md`).
- **Null on basic types.** The interpreter is a dynamic target: an `Int`,
  `Float`, or `Bool` can hold `null`, and an array read that is out of range
  gives `null`.
- **Unspecified order.** Do not print the order of `Reflect.fields`, of map
  keys, or of an unstable sort. Sort first. For the same reason, print a
  structure or a Map as a whole only when it has one field or entry: the
  interpreter prints the fields of a structure in the order of its own field
  table, and joins the entries of its native maps with `,` where the Haxe
  standard library and this target use `, `.
- **Process facts.** `Sys.args()`, the working directory, and the program path
  are different. The oracle runs inside the fixture directory, and the Ruby
  program runs inside its output directory.
- **Uncaught exceptions.** Both sides exit with status 1, so the status is
  compared. The message goes to stderr, which is not compared.
- **`trace`.** It prints `Main.hx:<line>:` before the value on both sides. Prefer
  `Sys.println`, so that an edit does not change the expected text. With more
  than one argument, the interpreter joins the values with `,`. This target uses
  `haxe.Log.formatOutput` from the Haxe standard library, which joins them with
  `, ` (see `trace_extra_arguments`).
- **Interpreter exit status.** A fixture can exit with a status other than 0
  (`Sys.exit(3)`, an uncaught `throw`). A fixture that the interpreter cannot
  compile is an `ORACLE-FAIL`. After an uncaught `throw`, the message must
  match too, so a Ruby crash at the same point is not counted as a match.

The lane does not prove these things: effects that the program does not print,
stderr text, timing, and code that no fixture runs.

## Where the fixtures come from

| Fixtures | Source |
| --- | --- |
| `area_<topic>` | Broad area programs from the 2026-11-29 compiler review. Each one holds many small cases that match the interpreter under both profiles. |
| `area_<topic>_gaps` | The cases of the same area programs that do not match today. Each is in the known-differences list. |
| Other names without a prefix | Minimal programs for one behavior each, from the correctness, runtime, and architecture reviews of 2026-11-29. A program that showed more than one bug was divided, so that each fixture shows one. `int_modulo_sign`, `int_overflow_wrap`, and `float_to_string` were written for this lane. |
| `ex_<id>` | Ported from the sibling project reflaxe.elixir. See the next section. |

The review programs were formatted with the repository formatter
(`npm run format:haxe`). `npm run format:haxe:check` also checks this directory.

## Provenance of the `ex_*` fixtures

The `ex_*` fixtures are ported from the differential corpus of the sibling
project reflaxe.elixir (`haxe.elixir.codex`, directory `test/differential/`),
as it was at commit `5f127d232`. That commit put the project under the MIT
License, copyright (c) 2025-2026 Marcelo Serpa. This repository is also under
the MIT License.

`ex_<id>/Main.hx` is the file `test/differential/<id>/Main.hx` of that commit.
The pull request numbers and tracker ids in the fixture comments
(`haxe.elixir.codex-*`) refer to that project. The files are the same as their
sources, with these exceptions:

- All files: the header line that gives the run command now gives the command
  of this repository (`npm run test:differential -- --fixture ex_<id>`).
- `ex_r16_keys_loop_pairs`, `ex_r17_keys_loop_stale`, and
  `ex_r18_name_drift_binders` used `#if elixir untyped __elixir__(...) #else
  ... #end` to put raw Elixir code in some functions. Each conditional is
  replaced by its `#else` branch, which is the code that the interpreter ran.
  Thus the comments that mention raw Elixir in those functions do not apply
  here. No fixture was dropped.

That project keeps the list of its own known differences, and the recorded
wrong outputs, for the Elixir compiler. They are not copied: the results here
are for the Ruby compiler.
