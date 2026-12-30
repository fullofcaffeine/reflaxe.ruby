# RailsHx Component Dependency Closure

Stable RailsHx does not require every Haxe standard-library module or a typed
facade for every Ruby standard-library API. It does require the complete
dependency closure of every RailsHx component slice that the project describes
as supported.

For a supported slice, all required Haxe language and std behavior, compiler
lowering, `hxruby` runtime behavior, direct `ruby.*` facades, Rails/gem APIs,
generated artifacts, and representative target execution must be covered by
mandatory evidence. If one of those dependencies is missing, the owning slice
must be implemented, narrowed, or made to fail closed before release. A green
unrelated reference-app path is not substitute evidence.

The machine-readable source is
[`railshx-component-dependencies.json`](railshx-component-dependencies.json).
Validate it with:

```bash
npm run test:railshx-component-dependencies
```

## What The Guard Proves

The guard checks that:

- every component family has an exact public claim marker, bounded scope,
  source roots, target dependencies, and compile/negative/target evidence;
- every named evidence command exists and is mandatory in the full,
  Rails-runtime, browser, or production CI lane that owns it;
- the shared Haxe std foundations are classified as covered by the upstream
  parity ledger;
- the generated-code runtime files are implemented in the std/runtime
  inventory;
- direct `haxe.*` and `sys.*` imports in maintained RailsHx, DeviseHx, and
  component examples are accounted for by the Haxe std parity ledger;
- no supported source imports or directly references an
  `upstream-fallback-candidate`, `ruby-override-needed`, or
  `unsupported-target-specific` parity entry; and
- direct `ruby.*` imports resolve to implemented typed facades in the committed
  std inventory.

Implicit language behavior such as strings, arrays, nullable values, functions,
exceptions, reflection, and JSON is owned by the shared compiler/std/runtime
evidence listed in the machine audit. Component-specific target behavior is
owned by the component commands. This combination avoids pretending that a
textual import scan proves runtime semantics.

## Audited Component Families

| Component family | Supported slice | Required target evidence |
| --- | --- | --- |
| ActionCable | Channels, connections, server-derived typed client subscriptions, streams, payloads, perform actions, and typed Minitest broadcast assertions | Generated Rails channel/request tests plus stock Haxe JS, Genes and browser-client sentinels |
| ActionController and routing | Controllers, lifecycle, params, [typed JSON requests and controller helpers](railshx-json-guide.md#a-wrong-request), [typed JSON pages](railshx-json-guide.md#lists-and-pages), route refs and Haxe-owned route DSL | Compile-time mismatch tests and Rails requests, including query counts and a Haxe client reading real page responses in `test:rails-json` |
| ActionMailer | Mailers, params, templates, attachments, previews and delivery | Generated Rails mailer tests |
| ActionView, HHX and components | Typed templates, helpers, forms, partials, layouts, capture and slots | Rails integration, Chromium and production dogfood |
| ActiveJob | Enqueue/perform, typed arguments, retry/discard and test adapter | Generated Rails job tests |
| ActiveRecord and migrations | Models, relations, documented query/projection slice and migrations | In-memory ActiveRecord result-adapter execution, SQLite migrations/integration and production dogfood |
| ActiveStorage | Attachments, attachables, signed IDs, direct upload helpers, reads and purge | Generated ActiveStorage Rails tests |
| ActiveSupport and instrumentation | Receiver facades, modern Rails zoned time through TimeZone/TimeWithZone, and typed Notifications events/subscriptions | Mandatory exact-Rails component runtime |
| DeviseHx | Typed model/scope/filter/params/routes/HHX/test/current-user contracts used by the reference app | Chromium and production reference app |
| Engines, autoload and concerns | Engine-local output, autoload integration, concern shape and host consumption | Ruby host execution plus mandatory exact-Rails concern runtime |
| Generators, adoption and tests | Public generators, explicit typed Hotwire scaffolds, Rails-owned adoption, ownership safety, test generation and optional typed FactoryBot calls | Focused generated compile/output checks, exact Prism migration-parser rejection tests, a no-write migration compiler round trip, mandatory real Rails generator loading, mixed-app Rails runtime and real FactoryBot tests under Minitest and RSpec |
| Reference application | Combined compile, Rails, database, browser, assets and production path | Rails runtime, Chromium and production lanes |
| Turbo and Hotwire | Typed client events/frames, server stream target/render/broadcast/refresh helpers, declaration-driven server contracts, browser-safe generated test hooks, explicit realtime scaffold composition, and fail-closed HHX/ERB target ownership | Compiler/generator diagnostics, mandatory Rails/Turbo refresh runtime, Chromium and production reference app |

The ActiveSupport, concern, and real Rails generator checks share
`npm run test:rails-component-runtime`. That command installs the exact verified
Rails version in an isolated Bundler context and sets `REQUIRE_RAILS=1`, so
missing gems fail instead of turning those runtime checks into optional skips.
The same Bundler context installs `hxruby` from the current source tree and
adds exact Prism `1.9.0` explicitly, as an application that uses migration
adoption does. It runs the closed migration parser
tests with Rails loaded on Ruby 3.3, 3.4, and 4.0. The general full suite also
runs `npm run test:migration-parser` for fast diagnostics and rejection proof.
It runs `npm run test:migration-adoption-dry-run` to prove that the closed
candidate compiles through the installed Ruby target and reparses to the same
operations without an application write. It runs
`npm run test:migration-ownership-transfer` to prove that a reviewed
migration moves to RailsHx ownership only with the digests of its review,
that recovery after a crash at each transfer step leaves no mixed ownership
state, and that a later compile cannot change or drop the transferred
migration without a digest-bound acceptance. It runs
`npm run test:migration-rewrite-review` to prove that the rewrite review
prints that acceptance only when the new Ruby performs the recorded
operations, and writes no application file. The review's optional database
comparison needs Rails and the `sqlite3` gem in the application bundle and
reports a skip without them. This static tracer does not replace
Rails database migration evidence. `npm run test:migration-adoption-parity`
is that evidence for SQLite: Rails runs the original migrations and the
compiler output on separate databases, and the gate compares them after each
migrate, redo, and rollback task. It is mandatory in the Rails runtime lane.
The ActiveRecord projection/grouped-count fixture similarly keeps compiler and
negative checks in the general full suite, while
`REQUIRE_RAILS=1 npm run test:active-record-result-runtime` installs the exact
verified ActiveRecord version plus the SQLite adapter when needed and executes
the populated-database result/map contract in every mandatory Rails matrix lane.

## Haxe Std Types In Rails Output

A Rails-mode compile writes a compiled Haxe std type only when the generated
Ruby or ERB refers to its Ruby constant, directly or through another written
std type (`reflaxe.ruby.rails.RailsStdSupport`). Calls that lower to native
Ruby or to `HXRuby` helpers need no std file. This rule closes the earlier gap
where Rails mode dropped every std type, so code such as `new haxe.ds.List()`,
`Lambda.count(...)`, or `haxe.Json.stringify(...)` compiled and then failed
with `uninitialized constant` (review finding ARCH-3).

- The written files are in `app/lib/railshx/runtime/haxe_std/`
  (`<output root>/hxruby/haxe_std/` in the legacy layout). The ownership
  manifest records them.
- `config/initializers/railshx_haxe_std.rb` tells Zeitwerk to ignore that
  directory and requires the needed `hxruby` runtime files and the std files
  in order. The files are not autoloadable: a nested type reopens its own
  parent class, load order matters, and file names follow Haxe modules.
- The same initializer is written, with the runtime files only, when a
  file needs the runtime and does not require it, and no std file is needed. A
  generated class requires `core.rb` itself. These files do not: a view, a
  mailer preview, a Haxe-authored test, and a class that throws or catches a
  Haxe value (it uses `hx_exception.rb`). Rails runs the initializers before it
  loads any of them. `scripts/ci/lib/runtime-reach.js` checks every snapshot
  case for a file that uses the runtime when nothing loads it first.
- No-reopen rule: a std file in Rails output never reopens a constant that
  Ruby, its standard library, or Rails already defines. Checked against a
  booted Rails 8.1 application, only Haxe `Math` and `Date` share a Ruby
  name. Every output mode writes them as `HxMath` (`hx_math.rb`) and `HxDate`
  (`hx_date.rb`), and every reference uses those names. Ruby's `Math` and
  `Date` keep their native behavior: `Math.log(8, 2)` works,
  `Math.sqrt(-1)` raises `Math::DomainError`, and `Date.new(2024, 1, 1)` is
  Ruby's. Haxe semantics stay available through the Haxe API, for example
  Haxe `Math.sqrt(-1.0)` returns `NaN`. The typed `ruby.Date` and
  `ruby.Time` facades are externs over the native classes and do not change.
  A plain Ruby compile uses the same two names, so generated Ruby that an
  ordinary Ruby program requires as a library leaves `Math` native too.
  `Type.resolveClass("Math")`, `Type.getClassName(Math)` and
  `Std.string(Math)` keep the Haxe name in both modes.
- A use of `Type.typeof` counts as a reference to the enum `ValueType`: the
  runtime helper `HXRuby.typeof` gives a value of that enum, and no generated
  text has to name it. An application that uses only other `Type` functions
  gets no `value_type.rb`. Raw Ruby that calls `HXRuby.typeof` itself is not
  found. No other runtime helper needs a std type that the output does not
  name: `HXRuby.is_of_type` and the type names test first that a constant
  exists.
- The reference scan reads printed Ruby and ERB code tags and does not
  interpret string literals. A string literal that spells a std constant, for
  example `"Type"`, can add one unneeded std file. It cannot remove a needed
  one, and because of the no-reopen rule the extra file changes no existing
  constant.
- A reference to a type under `reflaxe.*` fails the compile. Those types are
  compiler source and Rails mode does not write them.

Evidence: `npm run test:rails-std-support` (exact file set, Ruby execution
against the Haxe interpreter, the initializer, the negative fixture, and a
real Rails boot with eager loading when `REQUIRE_RAILS=1`) and the
`rails_std_support` snapshot. The grouped-count map runtime
(`runtime/hxruby/maps.rb`) still supplies `Haxe::Ds::StringMap` and
`Haxe::Ds::IntMap` when typed ActiveRecord grouping is the build's reason to
load it.

## Result And Limits

At the 2026-07-18 audit, the supported roots directly use only
Haxe/sys modules classified as covered. The direct Ruby facade imports are
`ruby.Date`, `ruby.File`, `ruby.StandardError`, and `ruby.Time`; all are
implemented and exercised by their owning ActiveSupport temporal,
ActiveStorage, and ActiveJob paths. No supported component imports
one of the unfinished Haxe parity candidates. This guard and the mandatory
Rails 8.1.4.1 runtime matrix on Ruby 3.3, 3.4, and 4.0 remain required by
exact-SHA canonical CI; hosted run identities are recorded in
[Live Release Protocol Evidence](release-live-evidence.md).

This result does not make a whole-Haxe-stdlib or whole-Ruby-stdlib claim. The
remaining parity candidates stay unavailable to the stable contract unless a
future supported component begins to require one. Adding such a dependency
will fail this guard until parity evidence is added. Likewise, each component
row covers only the documented slice, not every upstream Rails option, adapter,
or extension point.

## Maintenance Rule

When widening a public RailsHx component:

1. Update its scope and target dependencies in the machine audit.
2. Add compile and negative evidence for the new typed contract.
3. Add mandatory Rails, browser, or production evidence when behavior depends
   on the target runtime.
4. Add Haxe std parity or an implemented `ruby.*` facade before using a new
   dependency from supported source.
5. Keep unsupported upstream breadth outside the claim and fail closed when
   the compiler has enough information to diagnose it.
