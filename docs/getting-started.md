# Getting Started

This guide contains the setup and compiler details intentionally kept out of
the project README. Start with the source checkout when evaluating the current
stable `1.x` release line; packaged installation is covered in
[Packages And Installation](packages-and-installation.md). Packages are
distributed through GitHub Releases only.

## Choose An Adoption Direction

- **Haxe-first:** use Haxe as the normal source language for a Ruby library or
  CLI, or for a Rails application. Start with the smallest
  Ruby program, then use the text-report library/CLI for a complete non-Rails
  workflow. For Rails, the todo application shows nearly all owned app source in
  Haxe/HHX.
- **Ruby-first:** keep an existing Ruby or Rails system authoritative and add a
  typed component or boundary. Start with Ruby interop or the gradual-adoption
  example below.

Both paths emit ordinary Ruby artifacts and use the normal Ruby runtime and
ecosystem. Haxe-first minimizes day-to-day Ruby authoring, but target-level Ruby
knowledge remains useful for gem integration, operations, and debugging.

## Prerequisites

The exact supported versions live in the
[Compatibility Matrix](compatibility-matrix.md). The current CI baseline is:

- Haxe `4.3.7`
- Node.js `>= 22.14.0` with npm `>= 10.9.2`. Node 22 and Node 24 are the tested
  lines; canonical release jobs use Node `22.23.1` with npm `10.9.8`
- MRI Ruby `3.3`, `3.4`, or `4.0`; Ruby `3.3` is transitional and the local
  development pin uses primary Ruby `3.4.10`
- Rails `8.1` for RailsHx workflows; canonical CI locks Rails `8.1.4.1`, while
  other Rails lines remain permitted but unverified

The Rails examples also need the generated app bundles. The mandatory Rails
runtime task installs them when needed.

You do not install Haxe separately. `npm install` fetches the pinned Haxe
`4.3.7` through lix; on a fresh checkout, run it as `npx haxe`. CI verifies
Ubuntu 24.04 on x86_64 with SQLite. macOS works in practice for development
but has no CI lane; see the matrix for the other unverified platforms.

## Try The Smallest Ruby Program

From a source checkout:

```bash
npm install
npm run test:hello-world
```

The command compiles [`examples/hello_world/Main.hx`](../examples/hello_world/Main.hx),
runs the generated Ruby entrypoint, and compares real stdout with the committed
fixture. Pure-Ruby output carries support code: besides `main.rb`, this
one-line program emits Haxe standard-library shell files, a loader, and the
`hxruby` helper. Rails output is leaner; see [Try RailsHx](#try-railshx).

For a multi-file Haxe-first library and CLI with filesystem input, typed JSON,
failure exit codes, and a handwritten Ruby caller, run:

```bash
npm run test:rubyhx-cli
```

See [`examples/rubyhx_cli`](../examples/rubyhx_cli). The Haxelib package gate
also installs the current candidate ZIP into an isolated repository and compiles
that project through `-lib reflaxe.ruby`.

Run the broad default suite with:

```bash
npm test
```

## Compile A Haxe Entrypoint Directly

Set `ruby_output`, include the compiler and vendored Reflaxe source, load the
bootstrap/init macros, and select the Haxe main class:

```bash
haxe \
  -D ruby_output=out/ruby \
  -D reflaxe_runtime \
  -cp src \
  -cp examples/hello_world \
  -cp vendor/reflaxe/src \
  --macro "reflaxe.ruby.CompilerBootstrap.Start()" \
  --macro "reflaxe.ruby.CompilerInit.Start()" \
  -main Main

ruby out/ruby/main.rb
```

A direct compile takes several seconds. Use `npx haxe` when `haxe` is not on
your `PATH`. [Performance](performance.md) describes the compile-server recipe
for a faster edit loop.

For an installed Haxelib-compatible package, use `-lib reflaxe.ruby` instead of
source-checkout classpaths and macro wiring. See
[Haxelib Packaging](haxelib-packaging.md) for the exact consumer form.

## Compiler Defines

- `ruby`: injected automatically so application/library code can use
  conventional `#if ruby` target branches.
- `ruby_output=<dir>`: generated Ruby output directory.
- `reflaxe_runtime`: emits/copies required `hxruby` helpers.
- `reflaxe_ruby_profile=ruby_first|portable`: selects the semantic profile.
  `ruby_first` is the default; `idiomatic` remains a compatibility alias.
- `reflaxe_ruby_rails`: enables Rails output. The default layout is
  Rails-native: models, controllers, views, migrations, and routes go to
  `app/models`, `app/controllers`, `app/views`, `db/migrate`, and
  `config/routes.rb`. Generated support code goes to
  `app/lib/railshx/generated`, and runtime helpers to
  `app/lib/railshx/runtime`.
- `reflaxe_ruby_rails_layout=rails_native|legacy_haxe_gen`: selects the Rails
  layout. `legacy_haxe_gen` is the older layout that writes everything under
  `app/haxe_gen` and emits an autoload initializer. Keep it only for apps that
  already use it.
- `reflaxe_ruby_rails_output_root=<path>`: chooses a safe relative output root
  for the legacy layout, including engine/plugin layouts. Setting it without
  `reflaxe_ruby_rails_layout` selects the legacy layout.
- `reflaxe_ruby_strict_examples`: rejects raw `__ruby__` injection in repository
  examples and snapshots.
- `reflaxe_ruby_strict`: rejects raw `__ruby__` injection in user/project
  sources.
- `reflaxe_ruby_strict_policy=auto|on|off`: controls the strict boundary policy.
- `reflaxe_ruby_strict_erased_values`: in Rails mode, makes a runtime use of a
  class that has no Ruby constant (a view, routes, migration, test, or mailer
  preview class) a compile error. Without it the compiler prints a warning.
  The error becomes the default in the next major release.

See [Ruby Profiles](profiles.md) before choosing a non-default profile and
[Compiler Metadata](compiler-metadata.md) before using target metadata.

## Try Ruby Interop

The callable example proves Haxe-owned APIs can expose ordinary Ruby blocks,
keywords, forwarding, and method values to handwritten Ruby callers:

```bash
npm run test:ruby-callable-abi-example
```

Continue with:

- [`examples/ruby_callable_abi`](../examples/ruby_callable_abi)
- [Ruby Callable And Method ABI](ruby-callable-abi.md)
- [Ruby Extension Interop](ruby-extension-interop.md)
- [Ruby Stdlib Facades](ruby-stdlib-facades.md)

## Try RailsHx

To use RailsHx as a Haxe-first authoring path, prepare and run the canonical
generated Rails app:

```bash
rake todoapp:start
```

For the integrated edit loop:

```bash
rake todoapp:dev
```

The reference app demonstrates a workflow where nearly all owned application
source is Haxe/HHX: models, controllers, migrations,
routes, HHX views, Devise-backed auth, Turbo/ActionCable, Haxe-authored browser
code, Rails tests, Playwright, and a production build. See the
[RailsHx Skeleton And Todoapp Tutorial](railshx-skeleton-and-todoapp-tutorial.md).

Two focused guides explain the less familiar authoring layers:

- [Typed Views And HHX](railshx-typed-views.md) shows how TSX-like HHX catches
  markup, expression, locals, helper, route, field, and component mistakes
  before emitting normal Rails ERB.
- [Client JavaScript And Genes](railshx-client-javascript.md) explains why the
  canonical browser build uses the Genes custom ES-module generator rather than
  Reflaxe.Ruby or Haxe's stock JavaScript emitter.

To prove gradual adoption instead:

```bash
npm run test:rails-interop
```

That example keeps existing Ruby/ERB source authoritative while typed Haxe
consumes it and Ruby callers consume generated Haxe artifacts. See
[RailsHx Gradual Adoption](railshx-gradual-adoption.md).

## Generate Or Adopt An App

Rails-facing commands are normal Rails generators and Rake tasks. Common
entrypoints are:

```bash
bin/rails generate hxruby:install MyApp
bin/rails generate hxruby:scaffold Todo title:String isCompleted:Bool --controller
bin/rails generate hxruby:adopt --service LegacyPriceFormatter
bin/railshx-dev # or: bundle exec rake hxruby:dev
bundle exec rake hxruby:doctor
bundle exec rake hxruby:check
RAILS_ENV=production bundle exec rake hxruby:production
```

The complete command and ownership contract lives in
[RailsHx Generator Workflows](railshx-generator-workflows.md).

For failures, use Haxe/HHX locations from compile diagnostics and generated
Ruby/ERB paths from server backtraces. [Debugging Generated Applications](debugging.md)
documents the ownership lookup and the current source-correlation limits.
If a coding agent writes the code, give it
[Working With Coding Agents](agent-workflow.md).

## Where To Go Next

- [Why RubyHx](why-rubyhx.md) for the product model and tradeoffs.
- [Working With Coding Agents](agent-workflow.md) for the edit-check-fix loop.
- [Docs Index](README.md) for all RubyHx/RailsHx guides.
- [Production Readiness](railshx-production-readiness.md) for supported scope
  and mandatory gates.
- [Packages And Installation](packages-and-installation.md) for release ZIP/gem
  consumption.
- [Repository Development](development.md) for contributor checks and layout.
