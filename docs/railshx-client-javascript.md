# RailsHx Client JavaScript And Genes

RailsHx uses Genes for its canonical Haxe-authored browser lane. Browser code is
not compiled by Reflaxe.Ruby, and the generated Rails app does not use Haxe's
stock JavaScript emitter for this lane.

The precise relationship is:

- the build still invokes Haxe's JavaScript target with `-js`, so Haxe parses,
  types, applies macros, performs dead-code elimination, and exposes `js.*`
  browser types;
- `genes.Generator.use()` registers Genes through Haxe's custom JavaScript
  generator API, so Genes performs the final code emission instead of Haxe's
  stock single-file emitter;
- Genes writes readable split ES6 modules that Rails can serve through
  importmap and Propshaft;
- the Ruby/Rails server build remains a separate `-lib reflaxe.ruby` compile.

Genes is therefore a compile-time JavaScript emitter, not a Ruby runtime, Rails
runtime, browser server, or second application framework.

RailsHx vendors upstream [Genes](https://github.com/benmerckx/genes) `0.4.14`.
The vendored copy emits `async` functions for `@:async`, and it emits classic
ES modules.
It does not emit TypeScript, type declaration files, or React components. A
move to a newer Genes line is tracked as `haxe_ruby-5ef1.7`.

## Build Architecture

```text
server Haxe / HHX
  -> -lib reflaxe.ruby
  -> Reflaxe.Ruby
  -> generated Ruby, Rails artifacts, and ERB

shared or client Haxe
  -> Haxe -js + -lib railshx.client
  -> genes.Generator custom emitter
  -> split ES modules under app/javascript/railshx
  -> hxruby importmap rewrite
  -> Rails importmap / Propshaft / browser
```

The two compiles can share browser-safe Haxe types and constants, but neither
loads the other's target compiler. In particular, `railshx.client` excludes the
Ruby compiler macros and `std/ruby/_std` overrides.

## The Generated-App Contract

The starter and todoapp share this `build-client.hxml` contract:

```hxml
-cp src_haxe
-lib railshx.client
-lib genes
-D js-es=6
--macro genes.Generator.use()
--macro addMetadata('@:genes.disableNativeAccessors', 'haxe.Exception')
-main client.Boot
-js app/javascript/railshx/app.js
-D js-source-map
-D source-map-content
-D js-unflatten
--dce=full
```

The todoapp also enables `--macro reflaxe.js.Async.enable()` because it uses
the parser-valid `@:await expression` convenience. The generated starter uses
the typed `await(expression)` helper directly, so it does not need that extra
syntax macro. Both forms emit native JavaScript `await` inside a Genes-emitted
`@:async` function.

`-D js-source-map` makes Genes write a `.map` file beside each module. The
vendored Genes `0.4.14` ignores the generic `-D source-map` define, which
older generated apps pass; replace it. `-D source-map-content` puts the Haxe
source text into each map, because Rails serves the maps but not the `.hx`
files. Production precompile publishes the maps with the modules; see
[Debugging](debugging.md#views-and-assets) to opt out.

`-lib railshx.client` supplies the shared/browser-safe RailsHx APIs, including
typed Turbo helpers and shared hooks. `-lib genes` resolves the vendored Genes
source. The `-js` path tells Haxe and Genes where to root the module graph.

Compile through the RailsHx task:

```bash
bundle exec rake hxruby:compile:client
```

The task sets `HXRUBY_GEM_ROOT`, invokes Haxe, and then rewrites Genes' relative
module imports such as `./shared/Hooks.js` to bare importmap specifiers such as
`railshx/shared/Hooks`. Rails can then digest nested modules without breaking
their imports. Generated apps pin the entry module and module tree from
`app/javascript/railshx` in `config/importmap.rb`.

The rewrite covers `import`, `export ... from` and `import("./Name.js")`. It
reads the file as JavaScript, so text in a comment or a string does not change,
and it keeps the line numbers of the source maps. An `import()` whose name the
code computes, and a file outside the module tree, keep their text. The code is
`lib/hxruby/importmap_imports.rb`. The todoapp build uses the same file.

Direct `haxe build-client.hxml` compilation emits the Genes graph but does not
perform the RailsHx importmap rewrite. Use the Rake task for a deployable Rails
asset tree unless an app deliberately owns an equivalent post-process.

## Why Genes Is The Default

- **Rails-friendly modules.** Split ES modules fit importmap/Propshaft better
  than one flattened generated file.
- **No mandatory JavaScript bundler.** A default Rails app can serve the module
  graph through its existing asset conventions.
- **Readable generated code.** Modules, imports, classes, and native browser
  calls remain easier to inspect and diagnose than a monolithic compiler blob.
- **Typed Haxe authoring.** Haxe still owns type checking, completion, macros,
  target guards, a typed event and handler surface, and dead-code elimination
  before Genes emits. The Turbo and ActionCable facades use typed externs. The
  raw JavaScript that remains is `await` in `reflaxe.js.Async` and the fixture
  argument of `rails.test.playwright.PW`, which Haxe has no syntax for.
- **Native async/await.** Genes consumes `@:async`; RailsHx's typed
  `reflaxe.js.Async` helper lowers `@:await` or `await(...)` to normal JavaScript
  `await` without a RailsHx async runtime.
- **Normal Rails runtime ownership.** Turbo, ActionCable, importmap, Propshaft,
  the DOM, and browser APIs remain the runtime rather than a parallel client
  framework.
- **Server/client sharing where useful.** Typed payloads, enums, stream names,
  route/DOM hooks, and pure behavior can be shared while server-only and
  browser-only code stays separated by target boundaries.
- **Deterministic package setup.** RailsHx pins and vendors Genes `0.4.14`; the
  generated app does not depend on an ambient global Haxelib install.

Genes depends on `helder.set` `0.3.1` for compiler implementation support.
Neither dependency is loaded by the generated Ruby server at runtime.
`helder.set` is the one client dependency that the release files do not
contain. lix downloads it from the install directive in
`haxe_libraries/helder.set.hxml`. With plain Haxe, run
`haxelib install helder.set 0.3.1` once.

## Why Not Reflaxe.Ruby Or The Stock Haxe Emitter?

Reflaxe.Ruby owns the Ruby target and cannot emit browser JavaScript. Client
code must use Haxe's JavaScript target or another JavaScript toolchain.

The stock Haxe JavaScript emitter is a valid general Haxe tool, but it is not
the canonical generated RailsHx client contract today. Its normal flattened
output needs a different Rails asset strategy, and Genes-specific features such
as the documented `@:async` emission and split-module graph would not apply.

An application may deliberately own another browser setup, including:

- the stock Haxe JavaScript emitter plus an app-owned bundler or asset mapping;
- plain JavaScript or TypeScript alongside RailsHx server code;
- a separate frontend application that consumes RubyHx/RailsHx APIs.

RailsHx does not require all browser code to be Haxe. Those alternatives are
valid application ownership choices, but the generated starter, importmap
rewrite, async helpers, examples, and browser evidence specifically test the
Genes path. The production evidence for that path is asset precompilation and
a release-archive file check; no browser runs against a production-mode
server. A different emitter or bundler needs its own build and runtime
tests rather than being treated as equivalent automatically.

The focused [`shared_domain`](../examples/shared_domain) example deliberately
owns one such separate test: it uses the stock emitter under Node only to compare
portable domain semantics with generated Ruby. It is not evidence that stock
emitter output is the RailsHx importmap asset contract; the todoapp's Genes,
browser, and production lanes continue to own that contract.

## Runtime Shape And Boundaries

Genes runs during compilation. Its output can include generated support modules
for Haxe semantics and module registration, but there is no Genes process in
production. Rails serves static ES modules, and the browser executes them.

Haxe-authored client code should remain progressive enhancement around normal
Rails and Hotwire behavior. If Rails can render a partial or Turbo Stream, keep
that rendering in typed HHX instead of rebuilding the same HTML in JavaScript.
Use client Haxe for genuinely browser-owned behavior such as DOM events,
navigation polish, local state, and typed custom protocols.

## Packaging And Upgrade Ownership

Both the Haxelib-compatible ZIP and `hxruby` gem contain the pinned
`vendor/genes/**` source. Generated apps resolve it through their scoped
`haxe_libraries/genes.hxml`, while `railshx.client.hxml` points at the packaged
browser-safe `std/` surface.

Both files point at the installed gem through `${HXRUBY_GEM_ROOT}`, which the
`hxruby:*` Rake tasks set. lix reads `haxe_libraries/*.hxml` itself. Plain
Haxe asks Haxelib for each `-lib` and never reads those files, and
`railshx.client` and `genes` are not Haxelib packages. So with plain Haxe the
Rake tasks expand those two `-lib` lines from the same files before they start
the compiler (`lib/hxruby/haxe_libraries.rb`). The `-lib` names in
`build-client.hxml` are the same for both toolchains.

A Genes upgrade is a compiler-output change (`haxe_ruby-5ef1.7`). It must retain source provenance,
rebuild exact client snapshots, validate the importmap rewrite, compile the
generated app, run the real browser sentinel, and pass the production asset
lane before the pinned version changes.

## Evidence

```bash
npm run test:examples-compile
npm run test:full-stack-shared-behavior
npm run test:todoapp-rails
npm run test:haxe-playwright
npm run test:rails-app-generator
npm run test:haxelib-package
npm run test:gem-package
npm run test:haxe-libraries
npm run test:release-consumer-install
rake todoapp:playwright
rake todoapp:production
```

What these prove, and what they do not:

- `rake todoapp:playwright` runs `npm run test:todoapp-playwright`: Chromium
  against the reference app in development mode. Then
  `npm run test:todoapp-production-browser` starts the same app in production
  mode, and Chromium loads its digested modules from the importmap.
- `rake todoapp:production` precompiles the assets in production mode and
  checks the file list of the release archive. It does not run a browser.
- `npm run test:full-stack-shared-behavior` runs shared code under Node, from the
  stock Haxe JavaScript emitter and from Genes. It does not run a browser.
- The typed ActionCable client is compile-checked by `npm run test:action-cable`, and
  `npm run test:action-cable-browser` runs it against its channel in Chromium.

See [RailsHx Turbo](railshx-turbo-guide.md) for the app-facing Hotwire APIs and
[RailsHx Full-Stack Hotwire](railshx-full-stack-hotwire-design.md) for shared
server/browser ownership boundaries.
