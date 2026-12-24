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
starts one coordinated watcher. Each target compiles through its own managed
Haxe compile server, so a rebuild after an edit does not type the compiler, the
libraries and the whole app again (see
[Managed Compile Server](#managed-compile-server)). `bundle exec rake hxruby:start:watch`,
`WATCH=1 bundle exec rake hxruby:start`, and
`bundle exec rake 'hxruby:start[watch]'` remain compatibility aliases for the
same loop.

## Rebuild Behavior

The watcher is change-aware rather than a compile timer:

1. Find the input files of each target from its build HXML, and again after
   each change of an HXML file (see [Which Files Are Watched](#which-files-are-watched)).
2. Take the first source snapshot before the initial builds, so that an edit
   saved while they run gets its own rebuild.
3. Stay idle while those inputs are unchanged.
4. Coalesce an edit burst for the configured debounce window.
5. Rebuild each affected target once. A target is affected only when it reads
   the edited file (see [Which Targets an Edit Rebuilds](#which-targets-an-edit-rebuilds)).
   A shared file that both targets read rebuilds both once, side by side.
6. Print one line for each rebuild with its time and how it compiled, for
   example `[hxruby] rebuilt the server target in 812 ms (server)` or
   `(direct: <reason>)`.
   Each target prints its compiler output and its line together, when it ends.
7. Report a failed rebuild without terminating the watcher, so the next source
   edit can recover.

`hxruby:dev` tells its child watcher to skip its own initial compile because the
runner has already built both targets before Rails starts. This removes the old
duplicate initial server/client builds. It also replaces the old two-watcher
process layout with one scheduler, so shared edits are coalesced consistently.

The runner takes its source snapshot before these builds and leaves it in
`tmp/hxruby/deps/<session>/baseline.json`. The child watcher compares its first
poll with that file, so it rebuilds an edit that was saved during the builds or
before it started. If the file is missing or damaged, the child cannot know
what changed: it prints one line and builds every target.

Standalone target loops remain available:

```bash
bundle exec rake hxruby:watch          # server target
bundle exec rake hxruby:watch:client   # client target
bundle exec rake hxruby:watch:all      # coordinated server + client targets
```

Each standalone task compiles its target once before watching.

## Which Files Are Watched

The watcher reads the build HXML file of each target and follows what it names:

- included HXML files, `.haxerc`, and the `haxe_libraries/*.hxml` files of the
  libraries that the build uses;
- class paths, with the `.hx`, `.hhx`, `.hxml` and `.json` files in them;
- resource files;
- packages that `--macro include("...")` compiles, when the package name is a
  string literal.

It knows each spelling that Haxe 4.3.7 accepts:

| Option | Spellings |
| --- | --- |
| Class path | `-cp`, `-p`, `--class-path`; also with `=` |
| Library | `-lib`, `-L`, `--library` (Haxe accepts `-lib=name` but does not load the library) |
| Resource | `-r`, `-resource`, `--resource`; also with `=` |
| Working directory | `-C`, `--cwd`; also with `=` |
| Several builds | `--next`, `--each` |

As in Haxe, the rest of a line is the value. So a path can contain spaces, and
a `#` after a value does not start a comment.

You do not need to restart the watcher after you edit an HXML file. The edit
rebuilds the target once. The watcher then follows new class paths and other new
inputs, stops following the removed ones, and prints one line that names them.
The paths in the environment variables below are read only at the start.

**Packages in the app root.** The app root is always a class path, although no
`-cp` line names it. The watcher does not search the whole Rails app for Haxe
files on each poll. It reads the dependency list that Haxe writes in each
compile, and follows the directories of the root packages that the build used.
An edited, removed or added module in such a directory rebuilds the target.
The generated `build.hxml` compiles the Haxe-authored tests with
`--macro include("test_haxe")`, so a new test there rebuilds the server target
even in a new directory. The client build has no such line.

**When you must set `HXRUBY_WATCH_PATHS`.** The watcher cannot find these files:

- a file that is not a Haxe module and that a macro reads outside the class
  paths, for example a schema;
- a root package that no successful compile has read yet. This occurs when you
  save the `import` first, the build fails, and you then create the package. Save
  the importing file again, or set the variable;
- a root package in `build`, `log`, `node_modules`, `tmp`, `vendor` or a
  directory whose name starts with a dot. These hold dependencies or output, so
  the watcher does not follow them by itself.

## Compiler Output

When both targets must build, they compile at the same time. This includes the
initial builds of `hxruby:dev` and of the watch tasks. The watcher keeps the
output of each compile until that compile ends, then prints it as one block:
errors, warnings, hints and the result line. So the lines of the two targets do
not mix, and the target that ends first is reported first. An error in one
target does not stop the other one or hide its result. When an initial build
fails, the command stops after both builds ended.

Haxe itself prints errors and warnings only at the end of a compile. Only text
that a macro prints during the compile comes later than in a one-shot build.
The `Building <target>` line comes at the start, and before a direct compile
that replaces the server the watcher says why.

A failed rebuild prints the same `[hxruby] hint:` lines as the one-shot tasks,
both through a compile server and in a direct compile (see
[What the hints mean](agent-workflow.md#what-the-hints-mean)). The todoapp
watcher prints them too.

Ctrl-C and `SIGTERM` stop a running compile. Each compile has its own process
group, so a launcher such as the lix shim leaves no compiler behind.

## Which Targets an Edit Rebuilds

The server and client builds of a generated app share the `src` classpath, so
the classpaths alone cannot tell which target an edit affects. Each watch and
dev compile therefore adds `-D dump-dependencies` and a `dump_path` under
`tmp/hxruby/deps/<session>/<target>/`. Haxe writes there the files that the
compile read, for the target and for the macro context. The define changes no
output and has no measurable cost (see
[`performance.md`](performance.md#target-aware-rebuilds)).

A target rebuilds after an edit burst when:

- an added file is under its inputs (a new module can be found by
  `--macro include(...)` or `AppSources.include`, or can hide another one);
- a changed or removed file is not a `.hx` module (a macro can read an
  `.hxml`, `.json` or template file without Haxe recording it);
- a changed or removed `.hx` file is one that its last compiles read;
- its last compile failed, or it has no dump yet: then every change under its
  inputs rebuilds it, as before;
- a changed `.hx` file is outside the app and in a class path of the target. A
  warm server compile lists only the macro modules that it ran, so its dump can
  miss a macro module of the compiler or a library. The server of the target
  restarts for those files anyway.

So an edit under `src/client/` rebuilds only the client, a controller, model
or view rebuilds only the server, and a module that both builds import
rebuilds both. A skipped target is named in one line, for example
`[hxruby:watch] client does not read the changed files; not rebuilt.`

The set of files of a target is the union of its dumps in one watcher
session, so a warm dump never makes it smaller. The directory holds the session
id, so the watcher never reads a dump of another session; `hxruby:dev` writes
the dumps of its initial builds there for its child watcher.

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
| `HXRUBY_WATCH_PATHS` | empty | Extra paths shared by all targets, for files that the watcher cannot find (see [Which Files Are Watched](#which-files-are-watched)) |
| `HXRUBY_SERVER_WATCH_PATHS` | empty | Extra server-only paths |
| `HXRUBY_CLIENT_WATCH_PATHS` | empty | Extra client-only paths |

Extra path lists accept the platform path separator or commas. Keep generated output roots out of these lists, or an output rewrite may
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

`hxruby:dev`, the `hxruby:watch` tasks and the `hxruby:start` watch aliases
compile the server target and the client target through Haxe compile servers
(`haxe --wait`) that the watcher starts, checks and stops. A direct compile
parses and types the Ruby compiler or Genes, the Haxe standard library and the
whole app each time. The server keeps that work in memory.

One-shot commands (`hxruby:compile`, `hxruby:check`, `hxruby:test`,
`hxruby:db:migrate`), tests, CI and production builds still invoke the Haxe
compiler directly.

The output of a server compile is the same as the output of a direct compile.
The Ruby target generates the whole program on each compile, because
`hx_loader.rb`, `run.rb`, the runtime file set, and `.railshx/manifest.json`
depend on every type, and stale files are deleted only after a full
generation. Genes also writes every client module on each compile, with its
source map. `npm run test:warm-server-parity` compares both outputs after adds,
deletes, renames and body edits (see
[`testing-strategy.md`](testing-strategy.md#warm-compile-server-parity)).
Measured rebuild times are in [`performance.md`](performance.md).

Each rebuild prints every warning again until you correct its cause, also when
you edit another file. Haxe itself prints most warnings only when it types the
module. RailsHx keeps them with the module and prints them on each compile
(`std/reflaxe/macros/TypingWarnings.hx`). Two kinds can still be missing from a
rebuild: a warning of a macro in your app or in another library that calls
`Context.warning`, and a warning that Haxe finds in its passes after typing. A
macro of your own can call `reflaxe.macros.TypingWarnings.warn` instead.
`hxruby:check` compiles without the server and prints all of them.

How the watcher manages the server (`lib/hxruby/compile_server.rb`):

- **One launcher.** The same command runs `--wait` and `--connect`. When
  `haxe` is the lix shim, the watcher asks the shim once for the installed
  compiler (`haxe --run show-version`) and for the argument list with every
  `-lib` expanded (`haxe --run resolve-args`), and then runs the real binary.
  That saves the shim's Node startup (about 0.25 s) on each rebuild. If the
  shim cannot answer, or a `-lib` is left over, the shim runs both sides.
  With plain Haxe, which asks `haxelib path` for each `-lib` on every compile,
  the watcher asks `haxelib path` once when the server starts, so that the
  digest below can watch the library sources.
- **One server for each target.** The targets do not share a server. A server
  that had compiled a Genes build fails later Ruby builds with
  `Type not found 'genes.Register'`. A Haxe server also answers one compile at
  a time, so one server would make the two compiles of a shared edit wait for
  each other. The client server uses about 70 to 110 MB of memory for the
  repository todoapp.
- **Client builds that are served.** Genes on a server writes only the modules
  that changed, which leaves out modules and keeps old ones. The
  `railshx.client` library corrects that in
  `--macro rails.macros.HotwireContractMacro.enable()`. The watcher serves a
  client build only when its HXML files, or the `haxe_libraries` files that
  they name, have that line. Other client builds are direct, and the rebuild
  line says so. `bin/rails generate hxruby:install` writes the line; an app
  that an old release generated can add it to
  `haxe_libraries/railshx.client.hxml`.
- **Port and ownership.** The OS picks a free loopback port. The watcher
  writes `tmp/hxruby/compile-server-<target>.json` with the pid, the port and a
  digest of the Haxe command and version, the build arguments, the content of
  the HXML, `.haxerc` and `haxe_libraries` files, the resolved arguments, and
  the size and time of every Haxe source outside the app (the Ruby compiler,
  its standard library, Reflaxe, and with plain Haxe the classpaths that
  `haxelib path` gave for the `-lib` libraries).
- **Restart on change.** When the digest changes (an edited `build.hxml`, a
  new Haxe version, an upgraded gem), that rebuild is direct and the server
  restarts. Edits to the app's own sources never restart it.
- **Two saves in one second.** Haxe compares file times in whole seconds, so a
  file that is saved again in the second in which a compile read it (format on
  save, an agent that edits fast) looks unchanged to the server. Before each
  rebuild the watcher finds those files and tells the server to read them again.
- **Health check.** Before each rebuild the watcher runs
  `haxe --connect <port> -version` with a deadline (about 40 ms when healthy).
- **Fallback.** If the server is missing, does not answer, answers for another
  Haxe version, or dies during the compile, the rebuild runs as a direct
  compile, the watcher prints one line with the reason, and a new server starts
  in the background. A compile error in your code is not a server problem: the
  server reports it and stays.
- **Give-up.** After three server failures in a row (a start that failed, or
  a server that stopped, hung or did not answer), the session stops starting
  servers. The watcher prints one line that says so, and every later rebuild
  of the session is direct. A compile that a server answers resets the count,
  and a changed configuration is not a failure. Restart the watcher to try
  again. Without this, a Haxe that can never serve would cost a server start
  on every rebuild.
- **Shutdown.** The server runs in its own process group. Ctrl-C, `SIGTERM`
  and `SIGHUP` stop the watcher and kill that group. If the watcher itself is
  killed with `SIGKILL`, the server stays; the next watcher start kills it,
  but only when the recorded pid still runs `--wait <recorded port>`, and
  removes the dependency dumps of the killed session.

`hxruby:dev` runs its initial builds through the same servers and hands them to
the child watcher, so the first edit already gets a warm rebuild.

### Opt-Out

```bash
HXRUBY_NO_SERVER=1 bin/railshx-dev
```

Every rebuild is then a direct `haxe` run and each rebuild line
ends with `(direct: HXRUBY_NO_SERVER is set)`. The compile server is not
managed on Windows; rebuilds are direct there.

### Troubleshooting

| Symptom | What to do |
| --- | --- |
| Each rebuild says `(direct: ...)` | Read the reason in the line. `tmp/hxruby/compile-server-<target>.log` has the output of that target's server and `compile-server-<target>.restart.log` has the output of its last background restart. |
| `Compile server ... did not start` | Run `haxe --wait 6000` by hand in the app directory. If that fails, the Haxe installation is the problem; rebuilds stay direct until it works. |
| `The compile server ... failed 3 times in a row` | The session gave up on the server. Read the two log files that the line names, fix the cause, and start the watcher again. |
| An edit did not rebuild a target that uses it | A macro read the file without telling Haxe. Add the path to `HXRUBY_SERVER_WATCH_PATHS` or `HXRUBY_CLIENT_WATCH_PATHS` if it is not a `.hx` file, or make the macro call `Context.registerModuleDependency`. Report it if the file is a `.hx` module. |
| A rebuild looks wrong | Run `HXRUBY_NO_SERVER=1 bundle exec rake hxruby:compile` and compare. A difference is a compiler bug: report it with the edit that caused it. |
| A server is left after a crash | Start the watcher again, or kill the pid in `tmp/hxruby/compile-server-<target>.json`. |
| Two watchers run in one app | Each start replaces the other's server. Output stays correct, but both fall back to direct compiles. Run one watcher (`hxruby:dev` or `hxruby:watch:all`). |
| A probe is too slow on a loaded machine | Raise `HXRUBY_SERVER_PROBE_TIMEOUT` (seconds, default `5`). `HXRUBY_SERVER_START_TIMEOUT` (default `20`) bounds a server start and `HXRUBY_SERVER_COMPILE_TIMEOUT` (default `600`) bounds one served compile. |

## Repository Todoapp

The dogfood app exposes the same one-command shape:

```bash
rake todoapp:dev
```

It prepares the disposable Rails app once, starts Rails, skips the child
watcher's duplicate initial compile, and debounces repository Haxe/HHX/client
changes. The preparation step hands its source snapshot to the watcher in the
same way as `hxruby:dev`, so an edit saved during the bundle or database steps
also gets a rebuild. Its polling controls are expressed in milliseconds because the
watcher is Node-owned. The defaults are a 100 ms poll and a 50 ms debounce:

```bash
HXRUBY_WATCH_INTERVAL_MS=250 \
HXRUBY_WATCH_DEBOUNCE_MS=100 \
rake todoapp:dev
```

The todoapp watcher uses the same managed compile servers, one for the Ruby
target and one for the Genes client, through the command line of
`lib/hxruby/compile_server.rb`. Their ownership files are
`examples/todoapp_rails/tmp/hxruby/compile-server-<target>.json`. An edit under
the repository's `src/` changes the compiler itself, so that Ruby rebuild is
direct and its server restarts. An edit under `std/` does the same for both
targets, and an edit of Genes for the client.

It applies the [target rule](#which-targets-an-edit-rebuilds) of the packaged
watcher (`scripts/rails/lib/watch-targets.js`), with the inputs of each
build: the Ruby target reads `src/`, `std/`, `runtime/`, Reflaxe and
`examples/todoapp_rails/src/`; the Genes client reads the app sources, `std/`,
Genes, `haxe_libraries/` and `build-client.hxml`. Files under
`examples/todoapp_rails/src/rails/` and `src/assets/` are only copied into the
Rails app, so an edit there refreshes the app without a compile. A client-only
rebuild copies only the client modules, so Rails does not reload its Ruby
code.

Each rebuild prints `[todoapp] rebuilt <targets> in <ms> ms (<how>)`, for
example `rebuilt server in 2400 ms (server)` or `rebuilt client in 900 ms
(server)`. When two targets compiled in different ways, it names both:
`rebuilt server, client in 3100 ms (server server, client direct: <reason>)`. The time
covers the compiles and the copy into the Rails app. An edit that only the
materializer reads prints `refreshed the Rails app in <ms> ms (no compile)`.
`HXRUBY_NO_SERVER=1 rake todoapp:dev` keeps every compile direct, and
`node scripts/rails/todoapp.js stop-server` stops the servers that a killed
watcher left behind.

`rake todoapp:start:watch`, `WATCH=1 rake todoapp:start`, and
`rake 'todoapp:start[watch]'` remain aliases.
