# Compatibility Matrix

This document records the supported tool/runtime contract for `reflaxe.ruby`.
The source of truth is the packaged
[`lib/hxruby/support_matrix.json`](../lib/hxruby/support_matrix.json) manifest;
CI rejects drift between that manifest, workflows, package metadata, and this
guide.

## CI Baseline

| Surface | Versions | Status | Notes |
| --- | --- | --- | --- |
| Haxe | `4.3.7` | Supported | Pinned by `.haxerc` and `.github/workflows/ci.yml`. |
| Node.js | Node 22 from `22.14.0` | Primary build-tool line | CI exercises the minimum `22.14.0` patch and the current tested `22.23.1` patch. Every other CI lane and the release and repair jobs pin `22.23.1` with npm `10.9.8`. Node 22 reaches upstream EOL on 2027-04-30. |
| Node.js | Node 24 | Compatibility line | One compatibility lane exercises `24.22.3` with its bundled npm `11.19.1`. Node 24 reaches upstream EOL on 2028-04-30. |
| npm | `>= 10.9.2` | Supported with the tested Node lines | The release package-manager pin is `10.9.8`; each Node compatibility lane verifies the npm that its Node.js version bundles (`10.9.2`, `10.9.8`, `11.19.1`). |
| MRI Ruby | `3.4`, `4.0` | Primary | The full compiler/package suite and mandatory Rails runtime lane execute on both branches. |
| MRI Ruby | `3.3` | Transitional | The same full gates execute on 3.3 through its project sunset on 2027-03-31. New local development uses Ruby `3.4.10`. |
| Rails migration parser | Prism `1.9.0`, Ruby syntax `3.3` | Exact pin, checked when the parser runs | The parser admits untrusted source. Prism is an opt-in development dependency of migration adoption: the `hxruby` gem does not declare it, and the application adds `gem "prism", "1.9.0", group: :development`. All Ruby lanes install the same Prism version, and unrelated `hxruby` use does not load it. |
| Ruby 3.2 | EOL | Unsupported | Upstream support ended on 2026-04-01. The gem requires Ruby `>= 3.3`, and `hxruby:doctor` rejects this branch explicitly. |
| Rails fixture dependency range | `>= 7.0` | Accepted by current fixtures | This permissive Bundler floor lets conventional generated Rails code move forward; it is not evidence that every Rails version is independently supported. |
| Rails supported line | `8.1` | Supported stable line | Canonical runtime tests cover Rails 8.1 across Ruby 3.3/3.4/4.0. Patch releases within the 8.1 line are accepted without a doctor warning. |
| Rails runtime evidence | `8.1.4.1` | Exact locked lane | The committed reference lock and canonical runtime lanes exercise Rails `8.1.4.1` with SQLite. Rails 8.1 receives upstream security support through 2027-10-10. |
| Canonical platform | Ubuntu 24.04, Linux `x86_64` | Verified | macOS, Windows, ARM, Alpine/musl, JRuby, and TruffleRuby are unverified rather than implied support. Doctor reports that distinction. |
| Database runtime | SQLite | Verified | All Rails runtime lanes use SQLite. |
| Database migrations | PostgreSQL `17`, MySQL `8.4` | Verified for migrations only | `npm run test:migration-databases` compares generated migrations with hand-written Rails on both, with Rails `8.1.4.1` and Ruby 3.4; [the operation table](railshx-generator-workflows.md#postgresql-mysql-and-sqlite) lists what is proven and refused. Models, queries, and the rest of RailsHx are unverified there. MariaDB is unverified. |
| Browser/client | Chromium via Playwright; importmap-rails, Propshaft, Turbo, Genes | Verified stable lane | Other browsers and asset/bundler stacks are unverified. |
| Distribution | GitHub Releases | Supported channel | The checksum-verified Haxelib ZIP and `hxruby` gem asset are not published to the Haxelib or RubyGems.org registries. |

Generated fixtures require Rails `>= 7.0` without an artificial upper bound.
That accepted dependency range is deliberately broader than the support claim:
the verified RailsHx stable line is Rails 8.1, exercised at the locked Rails
`8.1.4.1` patch. Rails 7 and future Rails lines may work because RailsHx emits
conventional Rails artifacts, but they remain unverified until an executable
lane proves them. `hxruby:doctor` warns for those versions rather than rejecting
them.

The reference app requires json `>= 2.21.2` without an upper bound, and its
lock resolves json 3, so the Rails runtime, production, and browser lanes run
on json 3. On the supported Rails 8.1 line, json 3 needs Rails 8.1.4 or later.
Earlier 8.1 releases give `JSON.parse` its options as a positional hash, which
json 3 rejects with `ArgumentError` (given 2, expected 1) when Rails reads the
session cookie. The unverified Rails 8.0 line had no compatible release on
2026-12-09: 8.0.5.2 still passes the `quirks_mode` option, which json 3 rejects
as an unknown keyword. The same keyword breaks Rails releases before 7.2.4,
which 7.2.4 fixed. An application on such a Rails release keeps json 2 in its
own lock, and `hxruby:doctor` warns when the application `Gemfile.lock` pairs
json 3 with one of these ActiveSupport releases. The pure Ruby lanes,
`npm run test:json-parity` among them, use the default json gem of each Ruby
branch. That lane keeps `haxe.Json.parse` on the Haxe rules on every supported
json version: a duplicated key keeps the last value (json 3 would otherwise
reject it), and comments and unknown escapes are rejected (json before 3.0 and
before 2.17 would otherwise accept them).

Ruby lifecycle dates are checked against the official
[Ruby branch table](https://www.ruby-lang.org/en/downloads/branches/), Node
against the [Node release table](https://nodejs.org/en/about/previous-releases),
and Rails against the
[Rails support announcement](https://rubyonrails.org/2025/10/29/new-rails-releases-and-end-of-support-announcement).

## Diagnostics And Evidence Shape

`bundle exec rake hxruby:doctor` rejects Ruby below 3.3, Node.js below
`22.14.0`, and unsupported Haxe versions. It warns for untested Ruby
engines/branches, Node.js lines other than Node 22 and Node 24, loaded Rails
lines, and host platforms. A warning means the environment may work but is not
covered by the support evidence; it is not an incompatibility claim. Rails 8.1
patches are treated as one supported line while the lock records the exact patch
used by canonical CI. One warning is an incompatibility claim: the doctor reads
the application lockfile and warns when it pairs json 3 with ActiveSupport before
7.2.4, 8.0 through 8.0.5.2, or 8.1.0 through 8.1.3.x, because their
`ActiveSupport::JSON.decode` calls `JSON.parse` in a way json 3 rejects. The
warning names the fixed Rails release or a `gem "json", "< 3"` pin. It stays a warning because the application
boots and fails only when Rails decodes JSON, such as the session cookie.

The full compiler, snapshot, package-consumer, and Rails runtime matrices run on
Ruby 3.3, 3.4, and 4.0. The browser and production sentinels are representative
lanes on the primary Ruby 3.4 branch, which is also the release and local
development branch. They do not run on the transitional Ruby 3.3 branch, so its
retirement removes no browser or production evidence. The Node compatibility
gates exercise the declared minimum, the current tested Node 22 patch, and one
Node 24 patch. They run the support-matrix, version, and release-contract
checks only: the compiler, Rails, browser, and release lanes all use the Node 22
release pin.

The Node.js and npm ranges in `package.json` have a floor and no ceiling, for
the same reason as the Ruby and Rails ranges. Node 22 and Node 24 are the
tested lines. A newer Node.js line can install and run the tools, and
`hxruby:doctor` reports it as unverified.

The Rails migration parser needs one exact toolchain. Exact Prism `1.9.0` and
Ruby syntax `3.3` decide which untrusted source is admitted. That pin does not
restrict the `hxruby` gem: the gem has no runtime dependencies, so an
application can bundle it with any Prism version. The parser checks the exact
version when it runs and fails closed with the Gemfile line when the version is
missing or different. A parser upgrade requires focused rejection, package,
Bundler, Rails, and cross-Ruby evidence in a new release.

The packaged
[`lib/hxruby/stdlib_coverage.json`](../lib/hxruby/stdlib_coverage.json) catalog
uses those exact Ruby branches to classify selected core, standard-library,
default-gem, bundled-gem, and platform-specific domains. Its runtime gate checks
availability on each matrix job; an implemented entry covers only its listed
typed facade, not every API in that Ruby library or the whole stdlib.

The tested Ruby branches are an evidence and maintenance promise, not an upper
compatibility ceiling. The gem requires Ruby `>= 3.3`; newer Ruby versions may
work and produce an `hxruby:doctor` warning until a canonical lane verifies them.
The Rails dependency follows the same policy: Rails `>= 7.0` is installable,
Rails 8.1 is the maintained evidence line, and other lines warn without a hard
compatibility verdict.

## Lifecycle Retirement

`npm run ci:support-matrix` compares each support end date in
`lib/hxruby/support_matrix.json` with the current date. For the last 90 days of
a support window the check passes and prints a warning. After the end date the
check fails in every lane that runs it, which also stops the release job. The
failure lists each expired entry and the files to change.

To read that failure before its date, set a later date:
`SUPPORT_MATRIX_TODAY=2027-04-01 npm run ci:support-matrix`. The variable
accepts only today or a later date.

Retire each entry in one pull request before its end date. The steps are:

### Ruby 3.3 (support ends 2027-03-31)

1. In `lib/hxruby/support_matrix.json`, remove `"3.3"` from `ruby.branches`,
   `ruby.ciBranches`, and `railsHx.verifiedRuntime.rubyBranches`. Set
   `ruby.minimumVersion` to `"3.4"`. Add a `ruby.knownUnsupported` entry for
   3.3 with the upstream end-of-life date.
2. In `.github/workflows/ci.yml`, remove `"3.3"` from the `ruby_version` matrix
   of the `test` and `rails-runtime` jobs. No other job uses Ruby 3.3.
3. In `hxruby.gemspec`, set `required_ruby_version` to `">= 3.4"`. This stops
   installation on Ruby 3.3, so the owner decides which release type carries
   it.
4. In `lib/hxruby/stdlib_coverage.json`, remove `"3.3"` from `rubyBranches` and
   from each per-branch map. `docs/ruby-stdlib-coverage.md` describes the
   catalog.
5. In `test/support_matrix_test.rb`, update the Ruby branch list and the
   minimum-version cases.
6. Update the Ruby rows and paragraphs in this document, `README.md` (text and
   badge), `docs/getting-started.md`,
   `docs/railshx-production-readiness.md`, and
   `docs/release-publication-workflow.md`.
7. Keep `migrationParser.rubySyntaxVersion` at `3.3`. It is the Prism syntax
   profile for admitted migration source, not a Ruby runtime branch.

### Node 22 (support ends 2027-04-30)

Node 22 is the release toolchain, so this retirement moves the release pins to
Node 24. Do it early enough to watch one release publish from the new pins.

1. Choose one exact Node 24 patch and its bundled npm. Run the full CI graph on
   it, not only the compatibility lane.
2. In `lib/hxruby/support_matrix.json`, remove line `"22"` from `node.lines` and
   the 22.x entries from `node.ciVersions`. Set `node.minimumVersion`,
   `node.supportedRange`, `node.currentTestedVersion`, `node.releaseVersion`,
   `node.npmSupportedRange`, and `node.releaseNpmVersion` for Node 24. Mark
   line `"24"` as `primary`.
3. In `.github/workflows/ci.yml`, set `NODE_VERSION` and `NPM_VERSION`, the
   literal Node.js and npm pins of the `release` job, and the
   `node-compatibility` matrix and its npm `case`. Make the same pin changes in
   `.github/workflows/release-repair.yml`.
4. In `package.json` and `package-lock.json`, raise `engines` and set
   `packageManager` to the new npm.
5. In `scripts/ci/release-workflow-check.js`, update the exact Node.js, npm,
   `packageManager`, and `engines` assertions. Update the fake `node` version
   in `scripts/ci/gem-package-check.js`.
6. In `test/support_matrix_test.rb`, update the Node.js cases.
7. Update the Node.js and npm rows in this document, the toolchain table in
   `docs/release-publication-workflow.md`, `README.md`,
   `docs/getting-started.md`, and `docs/railshx-production-readiness.md`.

Add the next Node.js LTS line as a compatibility lane before the remaining line
becomes the only one.

## Local Development Notes

The repo pins local Ruby `3.4.10` with `.ruby-version`; `rbenv install` from the
repo root installs the primary local lane. Ruby 3.3 remains useful for checking
the oldest supported branch but is no longer the day-to-day default.

Some lightweight Ruby smoke tests can pass on older system Rubies, including Ruby `2.6`, but that is a convenience only. Rails-first output assumes modern Ruby and Rails baselines from the PRD.

The runtime file `runtime/hxruby/data_define.rb` includes compatibility behavior for older Rubies that do not provide `Data.define`; this is why Ruby `2.6` may emit `Data` deprecation warnings in local minitest output. Those warnings are expected locally and are not part of the supported Rails baseline.

Run `rake test:rails:runtime` from the pinned Ruby to install generated app
bundles and execute the mandatory Rails runtime integration and mixed-interop
tests locally. CI runs the underlying npm command across Ruby `3.3`, `3.4`, and
`4.0`. The plain `rake test`/`npm test` command remains friendly for fast
compiler work: it syntax-checks generated Rails artifacts and runs Rails runtime
tests only when the local bundles are already available.

## Profiles

| Profile | Define | Status | Purpose |
| --- | --- | --- | --- |
| Ruby-first | `-D reflaxe_ruby_profile=ruby_first` | Default | Ruby/Rails conventions win when they conflict with cross-target portability. |
| Portable | `-D reflaxe_ruby_profile=portable` | Available | Haxe-semantics-first contract. Still emit idiomatic Ruby where behavior is preserved. |

See [Ruby Profiles](profiles.md) for the full profile contract. `-D reflaxe_ruby_profile=idiomatic` and `-D ruby_idiomatic` remain compatibility aliases for `ruby_first`. Profiles are semantic guardrails in one compiler pipeline, not separate backends. `metal` is intentionally not a public Ruby profile; performance policy should use explicit optimizer/runtime defines instead.

## Ruby Callable ABI

| Feature | Haxe surface | Status |
| --- | --- | --- |
| Typed native Ruby block calls | `@:rubyBlockArg` plus a final precise function parameter | Implemented for inline, stored, nullable, zero-/multi-argument, generic, patch, module/concern, and constructor call shapes |
| Haxe-owned Ruby block methods | The same `@:rubyBlockArg` declaration on static, instance, constructor, module, or concern methods | Implemented with direct `yield` versus captured `&block` chosen by conservative escape analysis |
| Callback-local return safety | Ordinary Haxe `return` inside an inline callback | Implemented: non-tail returns use a strict lambda passed with `&`; tail-safe callbacks remain native blocks |
| Ruby-origin calls into Haxe-owned block methods | Normal Ruby `{ ... }` / `do ... end` syntax | Executable coverage, including optional/captured/forwarded blocks and required captured-block diagnostics |
| Typed Ruby keyword calls and Haxe-owned definitions | `@:rubyKwargs` plus a required anonymous-object/typedef carrier with required/`@:optional` fields | Implemented for inline, stored, arbitrary single-evaluation, structurally narrowed, native-named, static, instance, constructor, combined-block, and Ruby-origin shapes; optional presence and unknown-key rejection are preserved |
| Ruby rest parameters and splat calls | Final `haxe.Rest<T>` and Haxe `...values` | Implemented for static, instance, constructor, forwarding, inline/stored spread, and Ruby-origin calls; unsupported rest-plus-keyword/block declarations fail closed |
| Method values, override/interface inheritance, and `super` forwarding | Ordinary Haxe method values/inheritance | Implemented for static/instance/effectful-receiver captures, optional/combined block+keyword adapters, Rest/splat method values, unannotated overrides, base/interface static types, recursion, modules/concerns, native `super`, and fail-closed conflicts |
| Pure RubyHx Haxe-first and Ruby-origin contract | `examples/rubyhx_cli`, `examples/ruby_callable_abi`, and handwritten Ruby consumers | Implemented with a multi-file library/CLI, filesystem and typed-JSON runtime paths, failure exit codes, negative Haxe typing, isolated candidate-ZIP consumption, native callable ABI coverage, and direct handwritten Ruby calls into generated APIs |
| Array transform callable lowering | Haxe `Array.map` / `Array.filter` | Behavior-preserving backend calls emit native Ruby `map` / `select`; stored and non-tail-return callbacks retain strict lambda semantics; upstream parity and helper-removal policy are executable |

See [Ruby Callable And Method ABI](ruby-callable-abi.md) for the authoring,
lowering, diagnostics, and verification contract.

Typed-expression lowering is exhaustive and fail-closed. Unsupported compiler
intrinsics or statement-only shapes reaching value lowering are compile errors,
not generated `nil` placeholders; see [Ruby Compiler Correctness](compiler-correctness.md).

## Rails Mode

RailsHx satisfies the production-readiness gate for the documented stable `1.x`
contract. The supported surfaces below are tested and documented; see
[RailsHx Production Readiness](railshx-production-readiness.md) for the
mandatory runtime, deploy, security, API-completeness, generator, and support
gates that maintain that status. The typed API production audit is tracked in
[RailsHx Typed API Production Gap Audit](railshx-typed-api-production-gap-audit.md).
Unsafe boundary policy is tracked in
[RailsHx Escape Hatch And Security Audit](railshx-escape-hatch-security-audit.md).

| Feature | Define/tool | Status |
| --- | --- | --- |
| Rails output root | `-D reflaxe_ruby_rails` | Implemented |
| Custom Rails output root | `-D reflaxe_ruby_rails_output_root=<path>` | Implemented with safe relative path validation |
| ActiveRecord model surface | `rails.active_record.Base<T>` | Implemented |
| ActiveRecord compile-time model metadata | `@:railsColumn`, `Todo.f.title`, `Todo.typedColumnCount()` | Implemented without emitting runtime schema methods into Rails models |
| Typed ActiveRecord field refs | `Todo.fields.title` / `Todo.f.title : Field<Todo, String>`, `Todo.f.notes : NullableField<Todo, String>`, `Todo.railsParamKey : ModelKey<Todo>` | Initial form/params slice; string-to-field coercion is intentionally rejected |
| Typed ActiveRecord association refs | `Todo.associations.user` / `Todo.a.user : Association<Todo, User>` | Initial association query slice |
| Typed ActiveRecord relation chain | `Todo.none().reverseOrder().readOnly().select(Todo.f.title).distinct().where({completed: false}).whereNot({status: "done"}).whereIn(Todo.f.status, ["open"]).whereBetween(Todo.f.id, 1, 10).whereGt(Todo.f.id, 1).where(Todo.f.title.lower().eq("ship")).whereNotLte(Todo.f.id, 10).whereNull(Todo.f.notes).rewhere({status: "done"}).or(Todo.where({completed: true})).merge(Todo.where({status: "open"})).order(Todo.f.title.asc()).order(Todo.f.title.lower().asc()).reorder(Order.many([Todo.f.id.desc(), Todo.f.title.asc()])).offset(20).limit(10) : Relation<Todo, criteria>`, `Todo.pluck(Todo.f.title) : Array<String>`, `Todo.maximum(Todo.f.id) : Null<Int>`, `Todo.sum(Todo.f.userId) : Int`, `Todo.average(Todo.f.userId) : Null<Float>` inferred | Initial query slice; the criteria come from the declared `@:railsColumn` fields, and a model without any keeps unchecked criteria with warning `RHX2017` (`reflaxe_ruby_strict_model_criteria` rejects criteria on it) |
| Typed ActiveRecord projections/grouped counts | `Projection.pluck(Todo.where({...}), {id: Todo.f.id, title: Todo.f.title}) : Array<{id:Int, title:String}>`, `Projection.group(Todo, Todo.f.status, {status: Todo.f.status, todoCount: Todo.f.id.count()}) : Array<{status:String, todoCount:Int}>`, `Group.count(Todo, Todo.f.userId) : haxe.ds.IntMap<Int>`, `Group.countHaving(Todo, Todo.f.status, Todo.f.id.count().gt(1)) : haxe.ds.StringMap<Int>` | Initial projection/grouping/having slice |
| Typed ActiveRecord association queries | `Todo.includes(Todo.associations.user).joins(Todo.a.user)` | Initial association query slice |
| Typed ActiveRecord scopes | `@:railsScope public static function incomplete()`, `@:railsDefaultScope public static function orderedByTitle()` | Emits Rails `scope` / `default_scope` macros while preserving typed Haxe calls |
| Typed ActiveRecord find helpers | `Todo.find(1)`, `Todo.findBy({externalId: "x"})`, `relation.findBy({...})` | Initial query slice |
| Typed ActiveRecord existence/count/loading helpers | `Todo.exists({externalId: "x"})`, `relation.exists({...})`, `Todo.count()`, `relation.count()`, `Todo.first()`, `relation.last()` | Initial query slice |
| Model associations/validations/enums/callbacks metadata | `@:belongsTo`, `@:hasMany`, `@:hasOne`, `@:validates`, `@:railsEnum`, `@:beforeValidation`, `@:railsCallback("after_commit")` | Implemented initial typed metadata validation |
| Enum columns from a Haxe enum abstract | `@:railsEnum public var role:Role;` with `enum abstract Role(String)`; optional `{values: {...}, validate: true}` | Emits Rails `enum :role, {...}`. Names come from the Haxe type; typed criteria, writes, comparisons, and exhaustive `switch`. Rails runtime evidence in the todoapp model and request tests |
| Typed Rails migrations | `@:railsMigration({models: [...], knownModels: [...], externalTables: [...]})` + snapshot `MigrationOperation` values | Model-derived create-table compatibility plus production-preferred snapshot operations: `CreateTable` with typed id/id-type/primary-key/comment/temporary options, `ChangeTable` with typed column/default/null change, column/index rename, column/reference/index add/remove bulk blocks, guarded table-block foreign-key, unique-constraint, and exclusion-constraint add/remove including guarded constraint forms, check-constraint add/remove, guarded add-index, guarded remove-index with DDL options, and timestamp add/remove, `Column`, `Reference` with typed id-type/comment/index columns, typed foreign-key hashes including deferred validation, and polymorphic foreign-key diagnostics, `Index`, typed string/text/numeric/date/time/binary/json columns, typed column comments, typed index comments, using methods, index types, guarded concurrent index algorithms through `disableDdlTransaction`, MySQL index lock modes, operation-level MySQL DDL algorithms/locks for add/change/remove/rename column and remove-index operations, prefix lengths, opclasses, ordered columns, include columns, and nulls-not-distinct options, reversible comment changes, typed timestamp add/remove, typed join table create/drop with typed column options, checked extension enable/disable, checked schema create/drop/rename, checked enum create/drop/add/type/value rename, checked column bounds, idempotent create/drop tables, idempotent add/remove columns/references, typed reversible column removal, typed reversible bulk column removal, named/idempotent/deferrable foreign keys and named/idempotent foreign-key removal, named/idempotent indexes, named/idempotent index removal, reversible index renames, checked index enable/disable, typed default/null backfill changes, deferred FK/check validation including table-block validation commands, `AddReference`, `AddCompositeIndex`, `RemoveCompositeIndex`, safe named/idempotent check constraints, generic named constraint validation/removal, checked unique constraints including idempotent creation/removal and using-index conversion, checked exclusion constraints including idempotent creation/removal, rename/change-null, reversible destructive ops, migration version metadata, typed per-row `Backfill` in batches, and explicit SQL/data rollback |
| Migration rollback safeguards | Name-only index/foreign-key removals require `Reversible(up, down)`. Validation-only `ChangeTable` values stay separate. Generic generator `--force` cannot replace Rails-owned Ruby migrations. | Compiler and generator enforced. Real Rails apply/rollback/reapply gate. |
| ActionController surface | `rails.action_controller.Base` | Implemented |
| Strong params macro | `ParamsMacro.requirePermit(this.params(), Todo.railsParamKey, [Todo.f.title], {metadata: ["source"], tags: []})` | Typed field-ref validation and nested permit specs implemented; returns nominal `PermittedParams<Todo>` so Rails-owned parameter objects remain positional and model-scoped without `Dynamic` |
| Controller request/response facades | `request.requestMethod()`, `request.format().json()`, `request.formats()`, `request.contentMimeType()`, `request.variant().phone()`, `response.status()` | Initial typed extern facade slice, including MIME format, negotiated formats, content/media type, and variant inquirers |
| Rails action visibility | Private Haxe instance methods of `@:railsController`, `@:railsMailer`, `@:railsMailerPreview`, and `@:railsChannel` classes | Emitted below a Ruby `private` line, so Rails runs them as filters, handlers, and helpers but never as actions, client `perform` targets, mail actions, or previews; typed route targets and lifecycle `only`/`except` lists reject them (`RHX2024`); calls on another receiver use `__send__`. Jobs and cable connections keep public methods. Earlier releases emitted them public (`haxe_ruby-fj0j.41`). The accessors of private Haxe instance variables of controllers, mailers, and channels are below the `private` line too, and a public variable with a `null`/`never` writer gets a private `attr_writer` (jobs and cable connections keep public accessors unless `-D reflaxe_ruby_private_members` is set); a public variable with a public writer of a controller, mailer, or channel keeps its public accessor and warns (`RHX2033`, `reflaxe_ruby_strict_public_artifact_variables`). Earlier releases declared every accessor public (`haxe_ruby-fj0j.43`) |
| Controller lifecycle | `static final lifecycle = { beforeAction(authenticateUser, {only: [create]}); skipBeforeAction(loadTenant, {only: [runtimeOk]}); rescueFrom(RecordNotFound, notFound); }` | Contextual lifecycle DSL for filters, skip filters, and `rescue_from`; legacy method metadata remains compatibility-only |
| ActiveJob lifecycle/runtime | `static final lifecycle = { queueAs("mailers"); retryOn(StandardError, {attempts: 3}); discardOn(DeserializationError); }`, `performLater(...)`, `performNow(...)`, `rails.test.ActiveJobAssert` (Minitest) | Initial contextual lifecycle DSL plus typed enqueue helpers; runtime Rails lane covers queue/enqueue/perform, typed argument serialization/deserialization, retry re-enqueue behavior, and discard tracking through Rails' test adapter |
| Controller stores | `flash.notice("...")`, `flash.alert("...")`, `session().get(TodoSession.visitCount)`, `cookies().delete("key")` | Typed flash/session/cookies store slice; `flash` and `cookies()` store `String`; `session()` takes `SessionKey<T>` keys whose value types survive the JSON cookie serializer (`String`, `Int`, `Float`, `Bool`, arrays of them), with a Rails round-trip test. `FlashKey.of("warning")` declares another flash name, `CookieKey.of("todo_filter")` the name of a cookie, and a request test reads the three stores with the same keys. The `String` session keys of earlier releases warn (`-D reflaxe_ruby_strict_session_values` makes them errors) (`haxe_ruby-fj0j.39`) |
| Controller response statuses | `head(Status.noContent)`, `render({json: data, status: Status.created})` | Initial typed status-token slice lowering to Rails symbols |
| Controller render options | `render({json: data})`, `render({turboStream: [TurboStreams.replace(...), ...]})`, `render({plain: "...", layout: false})`, `RenderLocals.unchecked({...})` | Typed `RenderJson`/`TurboStreamBody`/`RenderLayout`/`RenderLocals` fields instead of `Dynamic`; hand-written template locals and Turbo Stream markup warn (strict defines: `reflaxe_ruby_strict_render_locals`, `reflaxe_ruby_strict_turbo_streams`) |
| Controller download responses | `sendFile(path, {filename: "todos.csv", disposition: SendDisposition.attachment, status: Status.ok})`, `sendData(csv, {...})` | Initial typed `send_file`/`send_data` kwargs slice |
| Controller HTTP freshness | `freshWhen({etag: "todos"})`, `stale({weakEtag: "todos", template: "controllers/todos/index"})` | Initial typed `fresh_when`/`stale?` kwargs slice |
| Controller CSRF policy | `protectFromForgery({with: ForgeryProtectionStrategy.exception, except: [index]})` | Initial typed `protect_from_forgery` lifecycle slice with strategy tokens and action refs |
| Controller respond_to | `respondTo(function(format) { format.html(...); format.json(...); })` | Initial typed format collector slice |
| Typed ActionView render locals | `ViewMacro.renderTemplate(...)` + `Template<TLocals>` | Implemented |
| RailsHx-owned template refs | `Template.of(ViewClass)` (a `Template<TLocals>` read from the view), `Template.layout(LayoutViewClass)` | Initial checked-template slice |
| External Rails template locals | `Template.existing("path") : Template<TLocals>`; `Template.external("path")` as lower-level escape | Initial interop slice |
| Rails template artifact generation | `@:railsTemplate(...)` | Implemented |
| Rails HHX inline templates | `@:railsTemplateAst(...)` + `return <div>...</div>` | Initial page/partial helper slice |
| Typed Rails partial locals object | `render(locals:TLocals)` + `locals.foo` projection | Initial locals slice |
| Typed ActionView template AST | `@:railsTemplateAst(...)` + `H`/`HtmlNode`/`HtmlAttr` | Initial lower-level AST slice |
| Typed ActionView partial composition | `H.partial(...)` + `Template<TLocals>` | Initial partial/component slice |
| Typed ActionView route/helper calls | `H.linkTo(...)`, `H.buttonTo(...)` + route externs | Initial helper slice |
| Typed ActionView form helpers | `<form_with scope=${Todo.railsParamKey}>`, `<form_with model=${todo}>` (scope from the record type), `<text_field name=${Todo.f.title}>`, `<search_field name=${Todo.f.title}>`, `<fields_for name=${Board.a.cards}>`, `<email_field name=${DeviseFormFields.email}>`, `<select name=${User.f.role} options=${Role}>`, `<select name=${Trip.f.cityId} options=${cities} value=${City.f.id} label=${City.f.name}>`, `<collection_radio_buttons>`, `<collection_check_boxes>`, `<field_errors name=${Todo.f.title}>`, `<text_area>`, `<check_box>`, `<submit>` | Initial typed field-ref form slice |
| Typed HHX control/helper tags | `<if>`, `<for>`, `<link_to>`, `<button_to>`, `<partial>` | Initial template/helper slice |
| Typed HHX helper label children | static text or `${...}` expression children | Initial helper slice |
| Typed HHX nested helper slots | `<link_to>...</link_to>`, `<button_to>...</button_to>` block-form content | Initial slot slice |
| HHX view-local helper methods | Static same-class scalar helpers in text/attributes and `HtmlNode` helpers in child-markup position | Implemented with compile-time inlining, typed arguments/returns, purity diagnostics, component snapshots, and todoapp dogfood |
| Typed RailsHx components | `Component<TLocals>`, `<component component=${...}>`, `Slot.content()`, `Slot.text(...)` | Initial ActionView capture/render partial slice; `Slot` is opaque: a `String` converts only with a deprecation warning, and a `<component>` slot local other than `Slot.content()` warns because the compiler drops it (`reflaxe_ruby_strict_slots` makes both errors) |
| Typed Turbo client helpers | `rails.turbo.Turbo`, `TurboVisitAction`, `TurboStreamAction` | Initial Haxe JS/importmap-friendly slice |
| Typed server-side Turbo streams | `TurboStreams.append/prepend/before/after/replace/update/remove/refresh`, synchronous and delayed `broadcast*To`, `broadcastRefreshLaterTo`, `StreamTarget`, `StreamName<TPayload>`, `TurboRefreshOptions`, `TurboRequestId`, `Template<TLocals>` | Rails-native `turbo_stream.*`/`Turbo::StreamsChannel` slice; targetless refresh, closed replace/morph and reset/preserve behavior, optional typed request-ID correlation, synchronous broadcasts, debounced refreshes, and six ActionBroadcastJob render broadcasts runtime-proven |
| Typed ActionMailer mailers | `@:railsMailer`, `@:railsMailerParams`, `@:railsMailerPreview`, `MailerMacro.mailHtml/mailText/mailMultipart`, `Template<TLocals>`, `MailParam<T>`, `AttachmentValue`, `MessageDelivery`, `MailMessage` readers, `rails.test.MailDeliveries`, `static final lifecycle = { defaults({...}); beforeAction(...); afterAction(...); aroundAction(...); }` | Initial typed mailer/template/preview slice plus generated Rails runtime lane for multipart bodies, headers, typed header defaults and before/around callbacks, typed string/hash/inline attachments, `deliver_now`, typed ActiveJob `deliver_later`, typed parameterized `.with(...)` params, and preview loading; a hand-written mailer `render({locals: ...})` warns (`MailRenderLocals.unchecked(...)` keeps it; `reflaxe_ruby_strict_mail_render_locals` makes it an error) |
| Typed ActiveStorage attachments | `@:hasOneAttached`, `@:hasManyAttached`, `Model.attachments.*`, `Attachable`, `Attachables`, `Blob`, `SignedId`, `<file_field direct_upload>` | Initial typed refs plus generated Rails runtime lane for signed-ID attach, typed hash attachables, blob metadata/direct-upload helpers, direct-upload file field rendering, download/read, and purge on one/many attachments |
| Typed ActionCable channels/subscriptions | `@:railsChannel`, `Channel<TParams, TPayload>`, generated `MyChannel.client:ChannelRef<TParams, TPayload>`, `Stream<TPayload>`, `SubscriptionParam<T>` | Stock Haxe JS and Genes client compile/runtime/negative smoke plus generated Rails `ActionCable::Channel::TestCase` runtime lane |
| Typed ActiveSupport instrumentation | `EventName<TPayload>`, `Notifications.instrument/subscribe`, `NotificationEvent<TPayload>` | Initial ActiveSupport::Notifications slice with mandatory exact-Rails runtime evidence |
| Typed Rails temporal APIs | `RailsTime.current()`, `RailsTime.zone()`, `TimeZone`, `TimeWithZone` | Modern application-zone slice with strict ISO/RFC3339 construction, native Time conversion, and exact-Rails runtime evidence; deprecated Ruby `DateTime` is not the canonical value type |
| Typed translations | `hxruby:gen:translations`, `Texts.todos.index.title()`, `rails.I18n` | Keys, values and HTML of the YAML locale files, generated as Haxe externs; Ruby locale files and dynamic keys other than `I18n.lookup` are outside it |
| Typed cache | `Rails.cache` with `CacheKey<T>`, `<cache key=${record}>` | `fetch`, `read`, `write`, `delete` and `exists` for values that survive `Marshal`, and cached parts of a view; `cached: true` for collections, `fetch_multi` and counters are outside it |
| Typed JSON responses | `render({json: asJson(todo, TodoJson)})`, `jsonPage`, `RenderJson` | A structure from the columns, associations and methods of a record, with `includes` for lists and [numbered pages](railshx-json-guide.md#lists-and-pages). Warnings for a model or a value without a JSON form become errors with `reflaxe_ruby_strict_json`. Cursor pagination and JSON:API are outside this contract. |
| Typed JSON request bodies | `jsonBody(OrderRequest)`, `BadRequest` | The JSON body as a value of a structure type: each value is checked, and a wrong one gives status 400 with its place. The rules of the app stay in the app |
| Typed JSON client | `class TodoApi implements JsonApi`, `JsonFailure` | One declaration for each request of a Haxe browser client. The Ruby build compares it with the routes, the rendered type and the body type. Actions that render in another method, engines and raw route lines are not compared, and the browser does not check the answer |
| Raw ERB template escape hatch | `@:railsAllowRawErb` | Implemented for migration/interop only |
| Mixed Rails/RailsHx adoption sample | `examples/rails_interop_app` + `npm run test:rails-interop` | Initial compile/static smoke |
| Existing Rails boundary adoption generator | `bin/rails generate hxruby:adopt` / `rake hxruby:gen:adopt` | Explicit service/template wrappers, source-backed service signature inference, source-backed extension contracts, Bundler gem inventory, and automatic strict YARD selection for gem constants |
| Rails migration adoption review | `hxruby:adopt --migrations --from <file> --dry-run` | No-write, one-file compiler round trip for the closed `add_column :string` and named single-column `add_index` catalog. `npm run test:migration-adoption-parity` runs the originals and the compiler output on separate SQLite databases and compares schema, rows, versions, redo, and rollback for its fixtures; `npm run test:migration-databases` compares the adopted fixtures on PostgreSQL and MySQL too |
| Rails migration ownership transfer | `hxruby:adopt --migrations --from <file> --transfer ...` / `--recover` | One reviewed migration from that catalog, bound to the four identity values of its dry-run report. Journaled commit of the Haxe source, generated Ruby, and manifest with crash recovery; `npm run test:migration-ownership-transfer` crashes the transfer at each step. Afterwards a compile that would change or drop the transferred migration stops with `RHX2025`, unless `-D railshx_rewrite_transferred_migration=<sha256>` accepts the reviewed new digest; `hxruby:clean` keeps it (`haxe_ruby-w7fn.2`). `--review-rewrite` compiles the current Haxe source without writing, compares the normalized operations of the recorded and new Ruby, runs the SQLite comparison when the bundle has Rails and sqlite3, and prints that define only for equal operations; `npm run test:migration-rewrite-review` (`haxe_ruby-w7fn.3`) |
| Rails app install generator | `bin/rails generate hxruby:install` / `rake hxruby:gen:app` | Implemented with typed starter controller, HHX layout/page, Haxe-owned root route, client JS, CSS/importmap, `hxruby:start`, and the change-aware `bin/railshx-dev` / `hxruby:dev` loop (`hxruby:start:watch` alias retained) |
| Route helper generator | `bin/rails generate hxruby:routes` / `rake hxruby:gen:routes` | Hardened for named Rails routes, nested/resource params, namespaces, member/collection routes, optional segments (also at the start of the path), globs, every HTTP verb, and mount-like rows; prints a line for each route that it skips (no name, `direct`, engine routes, `rails_*` names) |
| Haxe-owned route DSL | `@:railsRoutes` + `static final routes = { root(...); get(...); resources(...); }` | Initial slice: root, verb routes including `options`/`head`, typed `match(..., [GET, POST])`, typed controller/action refs, checked route aliases/path literals including optional and glob segments, resources/resource `only`/`except`/`param`, checked legacy `resourceName(...)`, nested `member`/`collection`, `namespace`, `scope`, `controller`, `defaults`, `constraints`, `redirect` with checked segments, `shallow` resources, `concern`/`concerns`, and generated `config/routes.rb` |
| ActionMailer generator | `bin/rails generate hxruby:mailer` / `rake hxruby:gen:mailer` | Generates Haxe-owned `@:railsMailer`, `@:railsMailerParams`, typed HHX html/text templates, `@:railsMailerPreview`, and Haxe-authored Rails test source |
| Template generator | `bin/rails generate hxruby:template` / `rake hxruby:gen:template` | Generates typed HHX view/partial source with checked Rails template paths and typed locals; raw ERB remains compiler output |
| Haxe-authored test generator | `bin/rails generate hxruby:test` / `rake hxruby:gen:test` | Generates `@:railsTest` sources using `@:railsTests static function define():Void`; Minitest is default, with explicit/auto RSpec adapter output under `spec/generated/**`. The Rails runtime lane runs generated RSpec output (an RSpec scaffold spec and the `rails_test_adapters` specs) with `rspec-rails` in an app set up by `rails generate rspec:install` |
| Scaffold generator | `bin/rails generate hxruby:scaffold` / `rake hxruby:gen:model` | Implemented: the seven actions, a shared form with an input for each column type, flash and validation messages, routes, and tests for Minitest or RSpec that the Rails runtime lane runs |
| Rails engine/plugin affordances | `--rails-output-root`, engine-local `reflaxe_ruby_rails_output_root`, generated autoload initializer | Initial engine-local output and host-consumption slice |

The rows above describe the current Rails MVP. The deeper typed Rails compiler layer is RailsHx; see [RailsHx Typed ActiveRecord Query Guide](railshx-query-guide.md) and, for open work, [the plan](plan.md). The original `haxe.ruby-wpi` epic is closed, and [the RailsHx roadmap](railshx-roadmap.md) is historical context.

## Strict Boundary Policy

| Define | Status | Behavior |
| --- | --- | --- |
| `reflaxe_ruby_strict_examples` | Implemented | Rejects raw `__ruby__` injection in examples and tests/snapshots. |
| `reflaxe_ruby_strict` | Implemented | Rejects raw `__ruby__` injection in project sources. |
| `reflaxe_ruby_strict_types` | Implemented | Rejects `Dynamic`, `Any`, an unchecked `cast`, `untyped`, `Reflect` access by name, and `js.Syntax.code` in app sources (`RHX2048`). See [Strict Types For App Code](strict-types.md). |
| `@:rubyAllowUntyped("reason")` | Implemented | Allows one place under `reflaxe_ruby_strict_types`. |
| `@:rubyAllowRaw` | Implemented | Narrow module/type escape hatch for policy-specific tests or framework-owned islands. |

See [RailsHx Escape Hatch And Security Audit](railshx-escape-hatch-security-audit.md)
for the full raw Ruby, raw ERB, SQL/string, `Dynamic`, file-backed macro, and
generator-inference policy.

## Ruby Extension Interop

| Feature | Surface | Status |
| --- | --- | --- |
| Typed instance mixin contracts | `@:rubyMixin` + `@:rubyInclude(Contract)` | Initial implementation |
| Typed prepend contracts | `@:rubyMixin` + `@:rubyPrepend(Contract)` | Initial implementation |
| Typed class-method mixin contracts | `@:rubyMixin` + `@:rubyExtend(Contract)` | Initial implementation |
| Extern extension consumption | `@:native("RubyConstant") extern class ...` plus extension contracts | Initial implementation |
| Haxe-owned mixin emission | generated Ruby `include`/`prepend`/`extend` | Initial implementation |
| Haxe-owned Ruby module authoring | `@:rubyModule("RubyModuleName")` | Initial implementation |
| Haxe-owned ActiveSupport::Concern authoring | `@:rubyConcern("RubyModuleName")` | Initial static output implementation |
| Typed monkey-patch/`using` contracts | `@:rubyPatch(ReceiverType)` plus Haxe `using` | Initial implementation |
| Typed ActiveSupport receiver facades | `rails.active_support.ObjectPresence`, `rails.active_support.StringFilters`, `rails.active_support.RailsTime`, `rails.active_support.TimeZone`, `rails.active_support.TimeWithZone` | Receiver extensions plus the bounded modern Rails zoned-time slice; see [Modern Temporal APIs](temporal-apis.md) |
| Generator-assisted contracts from Ruby source metadata | `hxruby:adopt --extension-source ... --extension-module ...` | Initial Ripper-backed implementation |
| Generator-assisted contracts from RBS | `hxruby:adopt --service Foo --rbs sig/foo.rbs` | Strict non-executing precise-or-omitted subset with scalar/nilable/Symbol/Array typing, canonical path checks, malformed-file failures, and no broad fallback types |
| Generator-assisted service contracts from YARD | `hxruby:adopt --service Foo --yard app/services/foo.rb` | Initial deterministic, no-execution, precise-or-omitted subset implemented |
| Automatic gem contracts from YARD | `hxruby:adopt --gem some_gem --discover` / `--write contracts` | Bundler-resolved `lib` discovery implemented with canonical path checks, reopened-constant aggregation, strict precise-or-omitted YARD contracts, and review-marked source fallback only for constants without YARD signatures |
| Generator-assisted contracts from broader Rails metadata/LLM suggestions | planned (`haxe_ruby-5ef1.44`) | Not implemented; LLM suggestions must remain advisory and pass compile/tests |
