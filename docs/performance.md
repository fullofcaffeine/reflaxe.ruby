# Performance Viability

This contract does not claim RubyHx or RailsHx outperforms handwritten Ruby,
Rails, another compiler, or another type system. Stable evidence instead answers
a smaller operational question: do representative authoring and
generated-runtime paths finish with bounded time, memory, and output growth on
the maintained stack?

Run the repeatable workload set from the repository root:

```bash
npm run benchmark:stable
```

The command writes `tmp/stable-benchmark.json` and prints a human summary plus
the same JSON to stdout. The canonical production job runs it with
`--require-rails` after the todo app production smoke has prepared its bundle.
Use `--samples 1` for a quick local implementation check; canonical evidence
always uses the default three samples.

## Measured Workloads

| Workload | What it measures |
| --- | --- |
| `rubyhx_cli_compile` | Clean compilation of the maintained multi-file pure-Ruby CLI/library example. |
| `railshx_server_compile` | Clean compilation of the RailsHx todo app's Haxe/HHX server source to Ruby, Rails artifacts, and ERB. |
| `railshx_client_compile` | Clean compilation of the todo app's Haxe client through Genes to JavaScript and source maps. |
| `rubyhx_cli_startup` | Startup and real fixture execution of the generated Ruby CLI. |
| `rails_production_boot` | Production boot of the already prepared generated Rails app through `rails runner`. |

Each sample records elapsed wall time and peak child RSS when the host's
`/usr/bin/time` supports it. Compiler workloads also record generated regular
file count and bytes. The JSON includes the exact Git SHA, OS, architecture,
CPU, available memory, CI image metadata, and Node/npm/Haxe/Ruby versions.

“Cold” means the first clean-output invocation in that process; repeat samples
still clean their outputs but may benefit from operating-system caches. Every
benchmark workload is a direct compile, so this contract does not relabel
repeated clean builds as incremental compilation, and it does not claim a
rebuild time for any app.

The RailsHx development watcher is a separate path. It stays idle on unchanged
inputs, removes duplicate initial compiles, debounces each affected HXML
target, and compiles the server target through a managed `haxe --wait` compile
server (see [Development Rebuild Latency](#development-rebuild-latency)).
One-shot, test, CI and production compiles remain direct Haxe invocations.

A compile through a server gives correct output, and
`npm run test:warm-server-parity` proves that. The Ruby target does not use
Reflaxe's partial generation on a server, because that generation dropped
loader requires and kept the files of deleted types. One local sample of the
todoapp server source (Apple Silicon, 2026-12-03, a busy machine, so treat the
values as a ratio and not as a promise):

| Compile | Time |
| --- | --- |
| Direct compile, no server | 6 to 10 s |
| Server, one controller, view or model edited, whole program generated | 1.3 to 2.0 s |
| Server, same edits, Reflaxe partial generation (wrong output) | 0.5 to 1.7 s |

The whole-program generation costs about 0.7 s for each rebuild of this app.
The server still saves the larger part: typing the compiler and the unchanged
user modules.

## Development Rebuild Latency

The watch and dev commands (`hxruby:dev`, `hxruby:watch`, `rake todoapp:dev`)
own a compile server for the server target. The lifecycle, the opt-out
(`HXRUBY_NO_SERVER=1`) and troubleshooting are in
[RailsHx Development Loop](railshx-development-loop.md#managed-compile-server).
`npm run test:compile-server` proves the lifecycle without timing gates.

What changed in the edit loop:

| Step | Before | Now |
| --- | --- | --- |
| Wait from a save to the start of the rebuild | 200 to 400 ms (0.2 s poll, 0.1 s debounce) | 50 to 150 ms in the Rake watcher, 100 to 200 ms in the todoapp watcher |
| Haxe launcher for each compile | lix shim, about 0.25 s of Node startup | the Haxe binary behind the shim; the health probe takes about 40 ms |
| Ruby target compile | direct: types the compiler and the app again | compile server: types only what changed, generates the whole program |
| Todoapp client compile | after the Ruby compile | beside the Ruby compile |

One local sample of the repository todoapp watcher
(`node scripts/rails/todoapp.js watch`, Apple Silicon, 12 cores, 2026-12-03).
Each row is the median of five rebuilds, each after one touched controller,
model or view file, with the range in parentheses. The machine was shared and
loaded (1-minute load average 40 to 49 during the runs), so every value is
slower than on an idle machine. Read the ratio, not the seconds:

| Watcher mode | Ruby target compile | Whole rebuild (Ruby, client, copy into the Rails app) | Load average |
| --- | --- | --- | --- |
| `HXRUBY_NO_SERVER=1` (direct compile) | 9.5 s (6.9 to 11.0) | 10.6 s (7.6 to 11.8) | 42 to 49 |
| Managed compile server | 3.1 s (1.9 to 3.3) | 3.6 s (2.4 to 4.0) | 40 to 41 |

Both rows already run the client compile beside the Ruby compile. The earlier
watcher ran it afterwards, so its whole rebuild was the direct Ruby compile
plus the client compile. A sample of that earlier sequence at a load average
of 65 to 83 was 28.7 s for the Ruby compile and 33.2 s for the whole rebuild.

An earlier sample of the same Ruby compile at a load average of 24 to 33,
taken by hand without the watcher, was 10.4 s direct and 1.7 to 2.2 s through
a server. The samples give a rebuild that is three to five times shorter.

Costs that remain:

- The first compile of a new server is a cold compile. `hxruby:dev` and
  `rake todoapp:dev` pay it in the initial build, before Rails starts.
- A rebuild after the server was replaced (a changed `build.hxml`, a new Haxe
  version, an edit to the compiler sources in this repository) is a direct
  compile, and the next one is the cold compile of the new server.
- The Genes client target still compiles directly.

## Profiling a Slow Compile

The cheapest profile is Haxe's own timer table with per-function macro
timing. Add these two flags to any RubyHx compile command:

```bash
haxe <the usual arguments> --times -D eval-times
```

`--times` prints the phase table. `-D eval-times` adds one row for each
compiler function that runs in the macro interpreter, with its call count.

Haxe 4.3.7 on Apple Silicon under-reports the `time(s)` column by a factor of
about 41.67. A build that takes 10 seconds of wall time shows a total of about
0.24. Do not quote these seconds. Use the table only for:

- the `%` and `p%` columns, which give each row's share of the total and of
  its parent row
- the `#` column, which gives the call count

For absolute time, measure the wall time of the whole command, for example
with `/usr/bin/time -l`. Compare a change against an unmodified checkout with
interleaved runs, because machine load changes the result more than most
compiler changes do.

Two patterns have caused large costs in this compiler:

- `Ref.get()` in a hot path. In the macro interpreter each call encodes the
  whole declaration again. `Ref.toString()` returns the type path or field
  name without that work. `reflaxe.helpers.ModuleTypeHelper.getCommonData`
  keeps a per-build memo for the cases that need more than the name.
- Lowering one sub-expression more than once. If each level of a nested
  expression lowers its child two or three times, compile time grows
  exponentially with the nesting depth. The `string_call_chain` snapshot case
  compiles a 40-call chain to catch this.

## Regression Policy

The script's reviewed limits are broad absolute caps intended to catch runaway
compiler work, memory growth, or output explosions. Any cap breach fails the
canonical production job and therefore blocks publication. Small wall-time
changes and high percentage spread do not fail the lane because GitHub-hosted
runner scheduling and hardware vary; maintainers inspect that evidence when
reviewing a release candidate.

This contract deliberately has no benchmark service, historical dashboard, or
tight relative timing gate. It also does not duplicate the Rails request, job,
browser, asset, or production correctness suites. Those mandatory exact-SHA
lanes remain the behavioral evidence. A future public claim about latency,
throughput, allocations, JIT behavior, or relative speed must first add a
purpose-built workload and an appropriately stable threshold.

At release-candidate review, record the exact canonical run URL and its JSON
summary alongside the other release evidence. Numbers from developer machines
are useful for investigation but are not substituted for the canonical Ubuntu
lane.
