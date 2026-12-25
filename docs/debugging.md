# Debugging Generated Applications

RubyHx and RailsHx keep debugging deliberately close to the target runtime.
They do not add a second server runtime. A Ruby error keeps its Ruby file and
line, and the Haxe file and line come after it.

## Source Contract

Use the source location that owns each stage:

- A Haxe compiler or RailsHx macro error points to the Haxe or HHX source that
  must change. Model-metadata errors (`@:validates` and association options)
  point at the metadata entry, its argument, or the field.
  [Working With Coding Agents](agent-workflow.md) explains how to read each
  diagnostic shape.
- A Ruby or Rails server backtrace points to generated Ruby or ERB. In
  development and in tests, each line of your code also has its Haxe place. See
  [Haxe Lines In Ruby Errors](#haxe-lines-in-ruby-errors).
- For a browser error, the developer tools use the
  source map emitted by the Haxe client build to show the Haxe file and line.
  Each map also contains the Haxe source text, so the tools can show the Haxe
  code. The `stack` string that JavaScript code reads still names the
  generated ES module. Those modules are split by Haxe type and stay readable.

`haxe.CallStack.exceptionStack()` and `callStack()` give the Ruby frames: the
generated file, the line, and the Ruby method. The class of the method needs
Ruby 3.4; before that it prints as `<unknown>`. A pure Ruby program with a
source map gives the Haxe file and line instead. Generated files are
intended to stay readable and deterministic so normal Ruby and Rails tools remain
useful. Ruby/Rails debugging knowledge is still part of operating the result.

## Haxe Lines In Ruby Errors

A Rails build writes `tmp/hxruby/source_map.json`. It names the Haxe line of
each generated Ruby and ERB line. With `gem "hxruby"` in the `Gemfile`, Rails
shows both places in the development error page, in the development and test
log, and in a failed test:

```text
app/models/todo.rb:42 (src_haxe/models/Todo.hx:17):in 'Todo#trim_text'
app/views/todos/_list.html.erb:9 (src_haxe/views/TodoListView.hx:17)
```

You have nothing to turn on. The Ruby place stays first, so editors and other tools
still find it. `exception.backtrace` does not change, and production loads none of
this. `BACKTRACE=1` shows the raw Ruby backtrace.

For a backtrace from another place, such as a production log or a CI job, use
the last compile of the same source:

```bash
pbpaste | bundle exec rake hxruby:trace
bundle exec rake hxruby:trace < trace.txt
bundle exec rake hxruby:trace FORMAT=json < trace.txt
```

The text comes back with the Haxe places in it. The paths can be those of
another machine: `/srv/app/models/todo.rb` is `app/models/todo.rb`. `FORMAT=json`
prints one document with a list of the generated lines in the text:

```json
{"schemaVersion":1,"tool":"hxruby","task":"hxruby:trace","ok":true,"frames":[
  {"ruby":{"file":"app/models/todo.rb","line":42},"haxe":{"file":"src_haxe/models/Todo.hx","line":17},"reason":null}
]}
```

`haxe` is `null` when there is no Haxe place. Then `reason` is `no_position`,
`file_changed` (the Ruby file is not the one that the last compile wrote), or
`file_missing`. Without a map the command stops with status 1.

### Pure Ruby

Pure Ruby output has a map only when you ask for it. Add this line to the
`.hxml` file:

```text
-D reflaxe_ruby_source_map
```

The output then has two more files, `hxruby/source_map.json` and
`hxruby/source_map.rb`, and `run.rb` loads the second one. `haxe.CallStack` then
gives Haxe files and lines. When an error ends the program, Ruby prints it as
before, and the Haxe places come first:

```text
Haxe positions of the error below:
  src/Main.hx:11 (main.rb:25)
/app/out/main.rb:25:in 'Main.deep': deep 0 (HxException)
```

`HXRUBY_RUBY_OUTPUT_ROOT=out rake hxruby:trace` also reads this map.

### What A Haxe Line Means

- **One Ruby line has one Haxe line.** When the compiler joins several Haxe lines
  in one Ruby line, you see the first of them.
- **An inlined function** has the line of the call, as in the Haxe interpreter.
- **A loop, a `switch` or a temporary variable** of the compiler has the line of
  the statement that needs it.
- **Code of a macro** has the line in the macro, or the line of the call when
  the macro gave it that position. Code of a library macro has the line of
  your call.
- **Some lines have no Haxe line**: library code, the metadata methods of a
  class, model declarations such as `belongs_to`, routes, migrations, and a
  template with raw ERB source. Then you see the Ruby line alone. A missing line is better than a wrong one.
- **The map belongs to the last compile.** After an edit of a Haxe file, compile
  before you read the lines. After an edit of a generated Ruby file, that file
  has no Haxe lines until the next compile.
- **Haxe files outside the directory of the compile** are not in the map.

### Turn It Off

In the reference app the map adds about 2 % of compiler work to a cold build and
about 3 % to a warm rebuild.

`-D reflaxe_ruby_no_source_map` writes no map in a Rails build, and deletes the
one of an earlier build. You can also delete `tmp/hxruby/source_map.json` at any time. It is not in
`.railshx/manifest.json`, and `.gitignore` of a Rails app covers `tmp`. The map
contains paths of Haxe files and no source text. Do not deploy it unless you
want to run `hxruby:trace` there.

## Server Workflow

Start with the non-mutating health report:

```bash
bundle exec rake hxruby:doctor
```

It reports the installed `hxruby`, Ruby, Haxe, Node, and loaded Rails versions;
the generated Ruby roots read from the server HXML; and the ownership manifest
version, output count, and generator source labels. It also reports missing
outputs and checksum drift. Manifest `source` labels identify the generator or
ownership path. The Haxe lines are in the source map.

Then rebuild and syntax-check the generated server output:

```bash
bundle exec rake hxruby:check
bundle exec rake hxruby:check CLIENT=1 ROUTES=1 ZEITWERK=1
```

When Rails still fails:

1. Read the first relevant application frame in the Ruby/Rails backtrace. Open
   the Haxe line that it names.
2. When it names none, inspect the generated Ruby or ERB file at the reported line.
3. Check its `# Generated by RailsHx.` header and `.railshx/manifest.json` entry
   to distinguish RailsHx-owned output from Rails-owned adoption code.
4. Change the owning Haxe/HHX or Rails-owned source, regenerate, and rerun the
   normal Rails request, job, mailer, test, or production command.

`HxException` is Haxe's `haxe.Exception` and a Ruby `StandardError`; classes
that extend `haxe.Exception` are its Ruby subclasses. `HxValueException`
carries a thrown value that is not an exception. `haxe.Exception.stack` is
empty on Ruby: call `haxe.CallStack.exceptionStack()` inside the `catch`.
`catch (e:Dynamic)` does not catch a Ruby exception outside `StandardError`; see
[Ruby Exceptions In A Haxe Catch](profiles.md#ruby-exceptions-in-a-haxe-catch).
Typed catches dispatch in Haxe source order. A `haxe.Exception` wildcard
adapts native Ruby errors to Haxe's message accessor, and explicitly throwing
that binding raises the original native object again. Unmatched typed catches
use Ruby's bare re-raise. Ruby raise-site backtraces, native exception identity,
and causes therefore remain available, so job retry logs and Rails error
reports retain their normal diagnostic shape.

## Views And Assets

RailsHx-owned HHX compiles to ordinary ERB. A render failure therefore reports
the generated template path and line, and the HHX line. Change the owning
HHX. Existing Rails-owned ERB remains its own source of truth.

For browser or production asset failures, run the client and production gates
separately so the failing owner is clear:

```bash
bundle exec rake hxruby:compile:client
RAILS_ENV=production bundle exec rake hxruby:production
```

Client HXML files generated by RailsHx pass `-D js-source-map` and
`-D source-map-content`. Genes then writes a `.map` file beside each module in
`app/javascript/railshx/**`, and each map contains the text of its Haxe
sources. Rails does not serve `.hx` files, so the browser needs that text.
Propshaft serves the maps with the modules and changes each
`sourceMappingURL` comment to the digested map path.

In production, `assets:precompile` copies the maps to `public/assets`, so
anyone can read the Haxe client source in them. To publish maps without the
Haxe text, remove `-D source-map-content`. To publish no maps, also remove
`-D js-source-map` and delete the old `.map` files in `app/javascript/railshx`.

An app generated by an earlier RailsHx version can have `-D source-map` in
`build-client.hxml`. The vendored Genes `0.4.14` ignores that define, so the
build writes no maps. Replace it with the two defines above.

The maintained Playwright lane exercises the importmap/Propshaft output in
development mode. The production lane precompiles the same assets, checks
that the digested entry module names its digested map, and checks the release
archive. It does not drive a browser.
