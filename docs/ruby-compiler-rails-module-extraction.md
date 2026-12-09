# RubyCompiler Rails Module Extraction Plan

`RubyCompiler.hx` is still the Reflaxe compiler entrypoint, but it now carries
too many RailsHx responsibilities directly: ActionView/HHX lowering, controller
and model artifact emission, ActiveRecord query lowering, Turbo/Hotwire helpers,
routes, migrations, generated tests, jobs, mailers, ActionCable, DeviseHx
companion behavior, artifact paths, and ownership decisions. This document maps
those responsibilities into focused modules so extraction can happen in small,
snapshot-backed steps.

## Design Shape

- Keep `RubyCompiler` as the orchestration root that Reflaxe calls.
- Move Rails-only decisions into `reflaxe.ruby.rails.*` modules with narrow
  typed APIs.
- Keep target-neutral Ruby lowering helpers separate from RailsHx helpers.
- Preserve generated Ruby/ERB exactly unless a bead explicitly approves drift.
- Add or audit snapshot/negative coverage before moving a surface that owns
  emitted output or diagnostics.
- Avoid companion-package package-name checks in core compiler modules; companion
  layers should contribute generic metadata/contracts that Rails modules consume.

## Responsibility Map

| Current surface in `RubyCompiler` | Target module direction | Coverage before/with extraction |
| --- | --- | --- |
| Rails artifact paths and safe path validation | `rails.RailsArtifactPaths` | Existing template/test/mailer/generator snapshots; negative path diagnostics through template/test generator smokes |
| Rails status/locals call-argument classification shared by structural and legacy emitters | `rails.RailsCallArgumentPlan` | Callable ABI smokes, controller/mailer runtime tests, snapshots, and the checked raw/print inventory |
| Rails test metadata, output identity, duplicate detection, and file rendering | `rails.RailsTestArtifacts` | Minitest/RSpec generator smokes, duplicate and adapter/path negative diagnostics, snapshots, runtime Rails tests |
| Mailer preview metadata, output identity, method validation, duplicate detection, and file rendering | `rails.RailsMailerPreviewArtifacts` | ActionMailer snapshots, focused negative diagnostics, Ruby syntax, and Rails preview runtime tests |
| ActionView/HHX node and attr lowering | `rails.RailsTemplatesCompiler` or `rails.action_view.*` | `test:components`, `test:todoapp-rails`, `test:action-mailer`, `test:snapshots`, negative HHX diagnostic fixtures |
| HHX sink policy for script, URL, and unsanitized-HTML positions | Existing `rails.RailsTemplateSinkPolicy`; node and attr lowering remains in `RubyCompiler` | `test:rails-literal-escaping` negative fixtures, the `_allowed_sinks` snapshot, and its Ruby render check |
| HHX printed-value rules: String `+` as one interpolated string, fail-closed markup values and compile-time-only static calls, flash facade reads | Existing `rails.RailsTemplateExpressionLowering`; `printTemplateExpr` remains in `RubyCompiler` and delegates | `test:rails-literal-escaping` negative fixtures, the `_expressions` snapshot, and its Ruby render check |
| HHX form scope: a field or attachment ref in a form-builder tag must belong to the model of the typed `<form_with>` scope | Existing `rails.RailsFormScopePolicy`; form lowering remains in `RubyCompiler` and calls it from `expectTemplateFormFieldName` | `test:rails-literal-escaping` negative fixtures and the exact-ERB check of the valid form (`test/rails_literal_escaping/form_scope_src`) |
| Turbo/Turbo Streams/Hotwire lowering | `rails.RailsTurboCompiler` | `test:turbo`, `test:turbo-streams`, browser sentinel, snapshots |
| Controllers, lifecycle, params, flash/session/cookies | `rails.RailsControllersCompiler` | `test:action-controller-params`, todoapp request/browser tests, lifecycle diagnostic tests |
| ActiveRecord result conversion for typed projections and grouped counts | Existing `rails.RailsActiveRecordResultLowering`; broader model/query lowering remains future `rails.RailsActiveRecordCompiler` work | `test:ruby-ast`, `test:active-record-model`, SQL string policy, snapshots, negative field/query diagnostics |
| Cross-model association option checks: `inverseOf`, `source`, and a has-many/has-one `foreignKey` against the other model's metadata | Existing `rails.RailsAssociationValidator`; `RubyCompiler` calls it once per emitted model. Options of the declaring model stay in `rails.macros.ModelMacro` | `test:active-record-model` positioned negative fixtures and the extern-target acceptance fixture |
| Haxe std types in Rails output: candidate registry, reference scan, pruning, load initializer, and the `reflaxe.*` diagnostic | Existing `rails.RailsStdSupport`; `RubyCompiler` keeps only candidate isolation and the end-of-compile call | `test:rails-std-support` (file set, Ruby and Rails eager-load execution, negative fixture) and the `rails_std_support` snapshot |
| Mailer classes and delivery lowering | `rails.RailsMailersCompiler` | `test:action-mailer`, mailer diagnostics, snapshots |
| Jobs | `rails.RailsJobsCompiler` | `test:active-job`, snapshots |
| ActionCable channels/connections | `rails.RailsCableCompiler` | `test:action-cable`, browser/live smoke where relevant, snapshots |
| Routes DSL and route artifact emission | Existing `RailsRoutesExtractor` / `RailsRoutesEmitter` modules plus a compiler adapter | `test:routes-dsl`, `test:routes-generator`, route parity dogfood |
| Migration options, typed operations, table and column checks, Ruby lines, and cross-migration order checks | Existing `rails.RailsMigrationsCompiler`; `RubyCompiler` calls `reset` and `prepare` and keeps the owned-file write | `test:migration-generator`, `test:migration-parser`, generated migration snapshots, `test:todoapp-rails`, and real Rails rollback |
| Migration rollback policy | Existing `rails.RailsMigrationSafety`, called by `RailsMigrationsCompiler` | `test:migration-rollback-safety`, `test:migration-generator`, generated migration snapshots, and real Rails rollback |
| Rails tests DSL lowering | `rails.RailsTestsCompiler` | `test:template-test-generator`, generated Rails test snapshots, negative DSL diagnostics |
| DeviseHx companion behavior | Generic companion/metadata registry consumed by Rails modules | DeviseHx core/controller tests, todoapp auth browser tests, strict current-required diagnostics |

## Extraction Order

Order the remaining slices by measured coupling, not by the list below. Before
a move, list the root members that the slice calls and the slice members that
the root calls. A slice that calls only pure typed-AST and metadata helpers
moves first, whatever its position here. The migration slice (see Implemented
Slices) moved this way ahead of the Turbo, HHX, and controller slices. The
numbered list is the original plan and remains the order for the slices that
do call expression lowering.

1. Extract pure Rails artifact path logic. This is low risk because it is
   deterministic and already covered indirectly by generated artifact snapshots.
2. Extract Rails test/mailer preview artifact helpers next; they share path
   validation and have focused smoke tests. This slice is complete through
   `RailsTestArtifacts` and `RailsMailerPreviewArtifacts`.
3. Extract Turbo/Turbo Streams call lowering. It is narrower than HHX templates
   and already has dedicated smoke/snapshot gates.
4. Split ActionView/HHX lowering after adding targeted negative diagnostics for
   helper tags, locals, and unsafe view-local helper bodies.
5. Split controllers and ActiveRecord last among common app surfaces because
   they coordinate many typed APIs and runtime semantics.
6. Introduce a companion-layer registry before moving more DeviseHx-specific
   behavior, so core compiler code stops learning gem package names.

## Implemented Slices

The first implemented slice extracts Rails artifact path normalization and
validation into `reflaxe.ruby.rails.RailsArtifactPaths`. `RubyCompiler` keeps
small delegating wrappers for now so call sites remain stable. This should
produce no generated-output drift; any drift means the extraction changed
behavior and must be fixed or explicitly documented under a separate bead.

The second slice moves Rails test and mailer-preview metadata parsing, output
identity, duplicate tracking, validation, and native file rendering into
`RailsTestArtifacts` and `RailsMailerPreviewArtifacts`. Typed-expression body
lowering and the owned-file write remain in `RubyCompiler`; the services accept
typed plans and rendered body lines and never depend back on the root. Focused
negative fixtures preserve the pre-extraction diagnostics, while snapshots,
Ruby syntax, and real Rails runtime tests preserve emitted behavior.

A supporting callable slice moves Rails status symbolization and typed
`locals:` projection into `RailsCallArgumentPlan`. The plan is deliberately
smaller than an AST or framework IR: it classifies the source value once, then
the structural `@:rubyKwargs` path builds RubyAST while remaining validated
Rails text emitters keep their explicit rendering boundary. The same slice
removes all raw/print-reembed sites from callable receivers, positional and
literal keyword arguments, and plain method-value capture.

A target-neutral supporting slice adds `compiler.RubyReferenceLowering` for
already-resolved Ruby constants, members, method values, and iterator
closures. It does not analyze Haxe types or depend back on `RubyCompiler`;
instead, the orchestration root selects a resolved owner/field and the service
returns structural RubyAST. Rails MIME and request-variant tokens live in the
separate one-way `rails.RailsStaticReferenceLowering` service so Rails policy
does not leak into the target-neutral helper. At that point, the two remaining
core-lowering inventory sites were ActiveRecord projection/grouped-count
logic; they stayed out of this target-neutral service so their Rails policy
could move into a Rails-owned extraction.

The following Rails-owned supporting slice moves those final projection and
grouped-count result adapters into `RailsActiveRecordResultLowering`. Before
this extraction, `RubyCompiler` printed a partially built query expression and
then inserted that text into a larger raw `map` or `each_with_object` fragment.
The service now builds the complete Ruby block as ordinary RubyAST: projection
rows are normalized once and copied into fixed string-key hashes, while grouped
count entries are converted into the requested Haxe string or integer map. A
simple `entry` parameter plus structural `entry[0]`/`entry[1]` access preserves
Ruby's hash yield without adding a special destructuring node. Compiler-owned
temporary names prevent the generated block from colliding with Haxe locals.
The service accepts a closed string-key/integer-key enum, so an unexpected
internal key-kind token fails in `RubyCompiler` instead of silently choosing a
map representation.
Field, aggregate, and predicate validation remains in the orchestration root
until the broader ActiveRecord compiler extraction earns its own vertical
slice.

The migration safety slice moves shared rollback rules into
`RailsMigrationSafety`. The service rejects operations that cannot describe
their rollback. It also rejects mixed `ChangeTable` blocks that lose schema
rollback. `RubyCompiler` still parses operations and emits the existing Ruby
shape. The service does not add a migration representation or another Ruby
emitter.

The migration compiler slice moves the rest of the migration surface into
`RailsMigrationsCompiler`: the `@:railsMigration` options, the typed
`MigrationOperation` lowering with its column, index, reference, and
constraint options, the table and column checks, the file text, and the
registry that checks timestamps and foreign-key order across migrations. The
move is mechanical. The function text is unchanged, the generated migrations
are byte-identical, and the diagnostics keep their text and positions.

The slice moved first because the measured coupling was small:

- The root called three slice functions, all from `emitRailsMigrationArtifact`
  and `registerRailsMigration`. The root now calls `reset` and `prepare`.
- The slice called seven members that stay in the root, and none of them
  lowers an expression or reads ambient compiler state. Two are model facts
  (`railsModelTableName`, `railsColumnInfoFromField`). The root passes them in
  as `RailsMigrationModelMetadata`, so the service has no dependency on the
  root. The functions that read model facts are instance methods; the rest
  stay static.
- `RailsColumnInfo` is now its own module because the root and the migration
  compiler both use it.
- The other five are small pure helpers with other users in the root:
  `hasMeta`, `quoteRubyStringForCode`, `unwrapTypedExpr`, `typedStringLiteral`,
  and `metadataStringLiteral`. The service has private copies, as
  `RailsMailerPreviewArtifacts` does for its helpers. A shared typed-literal
  helper module can replace both copies in a later slice.

The measurement script walks the class members of `RubyCompiler.hx`, selects a
set by name, and reports references across the boundary in both directions.
The same measurement shows the next uncoupled slice: the `@:railsRoutes` DSL
parsing (11 functions, about 445 lines) calls only `staticCallInfo` and
`unwrapTypedExpr`, and the root calls only `railsRoutesField` and
`railsRouteDecls`.

## Dependency And Root-Growth Guard

Run `npm run test:ruby-compiler-decomposition` to enforce the extraction
boundary. The guard requires the documented service modules and typed root
delegation, rejects any Rails service dependency back on `RubyCompiler`, blocks
reintroduction of moved helpers, and caps both root lines and root function
count at the post-extraction values. The current exact ceilings are 10,833
lines and 643 functions. The same guard enforces the one-way, no-raw/no-printer
contracts for target-neutral `RubyReferenceLowering` and Rails-owned
`RailsActiveRecordResultLowering`. Those ceilings should
move downward as later slices land; raising them requires an explicit reviewed
rationale.

The result-lowering review raised the initial 14,480-line ceiling by four
orchestration lines after real ActiveRecord execution exposed a missing runtime
dependency: request reset, conditional ABI publication, Rails bootstrap, and
runner ordering must remain lifecycle-owned by `RubyCompiler`. Map behavior and
bootstrap rendering remain in the focused service/runtime, the formatted root
matches the 14,485 pre-slice line baseline, and its function count remains down
from 781 to 779.

The migration compiler slice then lowered the root from 14,485 lines and 771
functions to 10,833 lines and 643 functions. The guard also requires the
`RailsMigrationsCompiler` contract, rejects a general expression lowering call
or static mutable state in it, and blocks the moved helpers from the root.

## Per-Step Regression Contract

No extraction slice is complete merely because its focused test passes. Before
finishing each RubyCompiler refactor step:

- run `npm run test:examples-compile` and keep every maintained example plus its
  expected-output contract green;
- run the complete `npm test` suite with no snapshot update unless a separate
  bead explicitly approves intentional behavior drift;
- run `rake test:rails:runtime` so Rails component, controller, mailer, job,
  storage, ActionCable, integration, and interop behavior is mandatory;
- run `rake todoapp:playwright` and `rake todoapp:production` for real browser,
  Rails test, Zeitwerk, asset, and release-archive evidence;
- keep Haxe formatting and `git diff --check` clean; and
- require the exact pushed SHA's canonical CI workflow to pass before closing
  the owning bead or starting the next extraction.
