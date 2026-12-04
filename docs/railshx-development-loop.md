# RailsHx Development Loop

Generated RailsHx apps have one preferred development command:

```bash
bin/railshx-dev
```

The script delegates to the dependency-free built-in runner:

```bash
bundle exec rake hxruby:dev
```

The runner compiles the server and client HXML targets once, starts Rails, and
starts one coordinated watcher. The server (Ruby) target compiles through a
managed Haxe compile server, so a rebuild after an edit does not type the
compiler and the whole app again (see
[Managed Compile Server](#managed-compile-server)). `bundle exec rake hxruby:start:watch`,
`WATCH=1 bundle exec rake hxruby:start`, and
`bundle exec rake 'hxruby:start[watch]'` remain compatibility aliases for the
same loop.

## Rebuild Behavior

The watcher is change-aware rather than a compile timer:

1. Discover each target's build HXML, included HXML files, `-cp` /
   `--class-path` roots, `.haxerc`, and the transitively referenced local
   `haxe_libraries/*.hxml` resolver files.
2. Take the first source snapshot after the successful initial builds.
3. Stay idle while those inputs are unchanged.
4. Coalesce an edit burst for the configured debounce window.
5. Rebuild each affected target once. A path shared by the server and client
   targets rebuilds both once.
6. Print one line for each rebuild with its time and how it compiled, for
   example `[hxruby] rebuilt the server target in 812 ms (server)` or
   `(direct: <reason>)`.
7. Report a failed rebuild without terminating the watcher, so the next source
   edit can recover.

`hxruby:dev` tells its child watcher to skip its own initial compile because the
runner has already built both targets before Rails starts. This removes the old
duplicate initial server/client builds. It also replaces the old two-watcher
process layout with one scheduler, so shared edits are coalesced consistently.

Standalone target loops remain available:

```bash
bundle exec rake hxruby:watch          # server target
bundle exec rake hxruby:watch:client   # client target
bundle exec rake hxruby:watch:all      # coordinated server + client targets
```

Each standalone task compiles its target once before watching.

## Configuration

The packaged watcher uses Ruby's standard library and works without Foreman,
Overmind, or a native filesystem-watcher gem.

| Variable | Default | Meaning |
| --- | --- | --- |
| `HXRUBY_HXML` | `build.hxml` | Server build contract |
| `HXRUBY_CLIENT_HXML` | `build-client.hxml` | Client build contract |
| `HXRUBY_WATCH_INTERVAL` | `0.1` | Snapshot interval in seconds; must be positive |
| `HXRUBY_WATCH_DEBOUNCE` | `0.05` | Edit-burst debounce in seconds; may be zero |
| `HXRUBY_NO_SERVER` | unset | Set to `1` to compile every rebuild directly, without the compile server |
| `HXRUBY_HAXE` | unset | Haxe command for the compile server and its fallback, instead of `haxe` on `PATH` |
| `HXRUBY_WATCH_PATHS` | empty | Extra paths shared by all targets |
| `HXRUBY_SERVER_WATCH_PATHS` | empty | Extra server-only paths |
| `HXRUBY_CLIENT_WATCH_PATHS` | empty | Extra client-only paths |

Extra path lists accept the platform path separator or commas. They exist for
macros that deliberately read app-local files which cannot be inferred from
HXML. Keep generated output roots out of these lists, or an output rewrite may
correctly look like another input edit.

A rebuild starts on the first poll that sees no new change after the debounce.
With the defaults, a single save starts its rebuild 50 to 150 ms after the
write; the earlier defaults (`0.2` and `0.1`) waited 200 to 400 ms. One poll is
a `stat` walk of the watched roots and takes about 10 ms for the repository
todoapp. An edit burst that lasts longer than the window costs one extra
rebuild; it cannot leave stale output, because the next poll sees the later
change.

For example:

```bash
HXRUBY_WATCH_INTERVAL=0.25 \
HXRUBY_WATCH_DEBOUNCE=0.15 \
HXRUBY_SERVER_WATCH_PATHS=sig,config/typed_inputs \
bin/railshx-dev
```

Missing build HXML files and invalid timing values fail before the long-running
loop starts. Missing explicitly configured extra paths remain in the snapshot,
so creating them later triggers a rebuild.

## Managed Compile Server

`hxruby:dev`, `hxruby:watch`, `hxruby:watch:all` and the `hxruby:start` watch
aliases compile the server target through a Haxe compile server
(`haxe --wait`) that the watcher starts, checks and stops. A direct compile
parses and types the Ruby compiler, the Haxe standard library and the whole
app each time. The server keeps that work in memory.

One-shot commands (`hxruby:compile`, `hxruby:check`, `hxruby:test`,
`hxruby:db:migrate`), tests, CI and production builds still invoke the Haxe
compiler directly.

The output of a server compile is the same as the output of a direct compile.
The Ruby target generates the whole program on each compile, because
`hx_loader.rb`, `run.rb`, the runtime file set, and `.railshx/manifest.json`
depend on every type, and stale files are deleted only after a full
generation. `npm run test:warm-server-parity` compares both outputs after adds,
deletes, renames and body edits (see
[`testing-strategy.md`](testing-strategy.md#warm-compile-server-parity)).
Measured rebuild times are in [`performance.md`](performance.md).

How the watcher manages the server (`lib/hxruby/compile_server.rb`):

- **One launcher.** The same command runs `--wait` and `--connect`. When
  `haxe` is the lix shim, the watcher asks the shim once for the installed
  compiler (`haxe --run show-version`) and for the argument list with every
  `-lib` expanded (`haxe --run resolve-args`), and then runs the real binary.
  That saves the shim's Node startup (about 0.25 s) on each rebuild. If the
  shim cannot answer, or a `-lib` is left over, the shim runs both sides.
- **One server for each target.** Only the server target is served. The Genes
  client target always compiles directly: a server that had compiled a Genes
  build failed later Ruby builds with `Type not found 'genes.Register'`, a
  direct client build is short, and no parity gate covers warm Genes output.
- **Port and ownership.** The OS picks a free loopback port. The watcher
  writes `tmp/hxruby/compile-server-server.json` with the pid, the port and a
  digest of the Haxe command and version, the build arguments, the content of
  the HXML, `.haxerc` and `haxe_libraries` files, the resolved arguments, and
  the size and time of every Haxe source outside the app (the Ruby compiler,
  its standard library, Reflaxe).
- **Restart on change.** When the digest changes (an edited `build.hxml`, a
  new Haxe version, an upgraded gem), that rebuild is direct and the server
  restarts. Edits to the app's own sources never restart it.
- **Health check.** Before each rebuild the watcher runs
  `haxe --connect <port> -version` with a deadline (about 40 ms when healthy).
- **Fallback.** If the server is missing, does not answer, answers for another
  Haxe version, or dies during the compile, the rebuild runs as a direct
  compile, the watcher prints one line with the reason, and a new server starts
  in the background. A compile error in your code is not a server problem: the
  server reports it and stays.
- **Shutdown.** The server runs in its own process group. Ctrl-C, `SIGTERM`
  and `SIGHUP` stop the watcher and kill that group. If the watcher itself is
  killed with `SIGKILL`, the server stays; the next watcher start kills it,
  but only when the recorded pid still runs `--wait <recorded port>`.

`hxruby:dev` runs its initial server build through the same server and hands
it to the child watcher, so the first edit already gets a warm rebuild.

### Opt-Out

```bash
HXRUBY_NO_SERVER=1 bin/railshx-dev
```

Every rebuild is then a direct `haxe build.hxml` run and each rebuild line
ends with `(direct: HXRUBY_NO_SERVER is set)`. The compile server is not
managed on Windows; rebuilds are direct there.

### Troubleshooting

| Symptom | What to do |
| --- | --- |
| Each rebuild says `(direct: ...)` | Read the reason in the line. `tmp/hxruby/compile-server-server.log` has the server's output and `compile-server-server.restart.log` has the output of the last background restart. |
| `Compile server ... did not start` | Run `haxe --wait 6000` by hand in the app directory. If that fails, the Haxe installation is the problem; rebuilds stay direct until it works. |
| A rebuild looks wrong | Run `HXRUBY_NO_SERVER=1 bundle exec rake hxruby:compile` and compare. A difference is a compiler bug: report it with the edit that caused it. |
| A server is left after a crash | Start the watcher again, or kill the pid in `tmp/hxruby/compile-server-server.json`. |
| Two watchers run in one app | Each start replaces the other's server. Output stays correct, but both fall back to direct compiles. Run one watcher (`hxruby:dev` or `hxruby:watch:all`). |
| A probe is too slow on a loaded machine | Raise `HXRUBY_SERVER_PROBE_TIMEOUT` (seconds, default `5`). `HXRUBY_SERVER_START_TIMEOUT` (default `20`) bounds a server start and `HXRUBY_SERVER_COMPILE_TIMEOUT` (default `600`) bounds one served compile. |

## Repository Todoapp

The dogfood app exposes the same one-command shape:

```bash
rake todoapp:dev
```

It prepares the disposable Rails app once, starts Rails, skips the child
watcher's duplicate initial compile, and debounces repository Haxe/HHX/client
changes. Its polling controls are expressed in milliseconds because the
watcher is Node-owned. The defaults are a 100 ms poll and a 50 ms debounce:

```bash
HXRUBY_WATCH_INTERVAL_MS=250 \
HXRUBY_WATCH_DEBOUNCE_MS=100 \
rake todoapp:dev
```

The todoapp watcher uses the same managed compile server for its Ruby target,
through the command line of `lib/hxruby/compile_server.rb`. Its ownership file
is `examples/todoapp_rails/tmp/hxruby/compile-server-server.json`. An edit
under the repository's `src/` or `std/` changes the compiler itself, so that
rebuild is direct and the server restarts. Each rebuild prints
`[todoapp] rebuilt in <ms> ms (server)` or `(direct: <reason>)`; the time
covers the Ruby compile, the direct Genes client compile, and the copy into the
Rails app. `HXRUBY_NO_SERVER=1 rake todoapp:dev` keeps every compile direct, and
`node scripts/rails/todoapp.js stop-server` stops a server that a killed
watcher left behind.

`rake todoapp:start:watch`, `WATCH=1 rake todoapp:start`, and
`rake 'todoapp:start[watch]'` remain aliases.
