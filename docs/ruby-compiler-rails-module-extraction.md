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
| ActionView/HHX node and attr lowering | `rails.RailsTemplatesCompiler` or `rails.action_view.*` | `test:components`, `test:action-mailer`, `test:snapshots`, `test:negative -- rails_views` |
| HHX sink policy for script, URL, and unsanitized-HTML positions | Existing `rails.RailsTemplateSinkPolicy`, with `rails.RailsTemplateUrlShape` for the scheme and host that a URL expression fixes, and `rails.RailsSvgAnimationPolicy` for the link that an SVG `animate` or `set` writes; node and attr lowering remains in `RubyCompiler` | `test:rails-literal-escaping` negative fixtures, the `_allowed_sinks` snapshot, its Ruby render check, and the `url_origin_src` views |
| HHX printed-value rules: String `+` as one interpolated string, String and Array members through `RubySpecialCalls.memberCall`, fail-closed markup values and compile-time-only static calls, flash facade reads | Existing `rails.RailsTemplateExpressionLowering`; `printTemplateExpr` remains in `RubyCompiler` and delegates | `test:rails-literal-escaping` negative fixtures, the `_expressions` snapshot, and its Ruby render check; for members, the `rails_view_core_members` snapshot and its Rails render in `test:rails-component-runtime` |
| Literal text of a view: `<%` as `&lt;%`, the ERB literal `<%% ... %>` in raw-text elements such as `<script>`, and the compile error for the text `# locals: (...)` | `rails.RailsTemplateLiteralText`; `RubyCompiler` marks the scope of a raw-text element, and `macros.RailsInlineMarkup` asks which elements hold code | The `rails_view_raw_text` snapshot, its Rails render, and the negative markup in `test:components` |
| Grouping of operators in HHX values: the text of a template expression carries the level of its outermost operator, and only `binary`, `unary`, `conditional`, and `followedBy` can join it to other text | `rails.RailsTemplateCode`, on the Ruby table of `ast.RubyPrecedence`; `templateCode` in `RubyCompiler` returns it for each expression form | The `rails_view_grouping` snapshot, the generated operator trees in `test:components`, its Rails render in `test:rails-component-runtime`, and the source guard in `test:ruby-compiler-decomposition` |
| Operators in HHX values: the value of ordinary code from `compiler.RubyArithmeticLowering`, and the Haxe text of a quotient that was an Integer in 1.x | `rails.RailsTemplateArithmetic`, with the number class on `rails.RailsTemplateCode` | The `rails_view_arithmetic` snapshot, the generated operator trees in `test:components` (against ordinary Ruby and the interpreter), and the Rails render in `test:rails-component-runtime` |
| State changes and other effects in HHX expressions: `RHX2037` for `++`, `--`, and assignments, and the test whether a helper argument may run more than once | `rails.RailsTemplateEffects`; `railsTemplateAstBody` in `RubyCompiler` calls `check`, and `RailsViewHelperInlining.runsInPlace` calls `hasEffect` | The `rails_view_values` snapshot (`_state`, `_helpers`), the warning and strict-define checks in `test:components`, and its Rails render in `test:rails-component-runtime` |
| View-local helpers inside a subtree that the ordinary compiler lowers (nested ternary, inlined block, lambda, object literal): the body replaces the call, and each argument runs once; `RHX2035` for a recursive helper; default arguments of a helper in every position | `rails.RailsViewHelperInlining`; `templateRubyCode` in `RubyCompiler` calls it, and each helper call gets its arguments from `withDefaults`. `rails.RailsViewNullability` tells which argument needs no null check | The `rails_view_arithmetic` (`_helpers`) and `rails_view_values` (`_defaults`) snapshots and their Rails renders; a `test:rails-literal-escaping` negative fixture |
| Object literals passed to a structure-typed template local: `RHX2034` when the view reads a field of the literal on every render | `rails.RailsObjectLiteralLocals`; `RubyCompiler` calls `checked` once in `filterTypes`, and `rails.macros.ViewLocals` proves the read | `test:components` negative fixtures, the `rails_structure_locals*` snapshots, and the Rails render in `test:rails-component-runtime` |
| HHX form scope: a field or attachment ref in a form-builder tag must belong to the model of the typed `<form_with>` scope | Existing `rails.RailsFormScopePolicy`; form lowering remains in `RubyCompiler` and calls it from `expectTemplateFormFieldName` | `test:rails-literal-escaping` negative fixtures and the exact-ERB check of the valid form (`test/rails_literal_escaping/form_scope_src`) |
| `<fields_for>`: the association ref, the record that the form needs, the model of the inputs inside, and the name of the inner form builder | `rails.RailsFieldsFor`; `lowerTemplateFormFieldsFor` in `RubyCompiler` prints the tag | The negative cases `rails_views/fields_for_*`, the `rails_test_helpers` snapshot, and its Rails run in `test:rails-test-helpers` |
| Records inside a keyword, such as the rows of nested attributes: the Ruby names of their keys | `compiler.RubyKeywordRecords`, on the schema that `RubyCallableShape` reads; `RubyCompiler` keeps the keyword call | `rails-test-helpers-smoke.js` (writes in Rails), snapshots |
| Model column types: the database type, NULL, the default and the digits of a column that a migration writes (`RHX2054`, `RHX2055`) | `rails.RailsColumnTypes` reads the column, and the `asJson` macro uses it too; `rails.RailsColumnChecks` reports the mistakes, for `RailsMigrationsCompiler` and `RailsMigrationModelKeys` | The negative cases `rails_migrations/model_column_*` and the Rails run in `test:rails-model-contracts` |
| HHX model refs as text: a field, attachment or association ref (`Model.f.x`) is a compile-time name, so it must not be a label or any other printed value | Existing `rails.RailsTemplateRefPolicy`; `RailsTemplateSinkPolicy` calls `checkLabel` in its typed walk, and `printTemplateExpr` in `RubyCompiler` calls `rejectPrinted` | `test:rails-literal-escaping` negative fixtures (`InvalidRefLabel*Main`, `InvalidRefPrinted*Main`) and the exact-ERB check of String labels (`views.StringLabelView`) |
| Model refs as values: outside the typed APIs, a read of a ref table (`Model.f`, `Model.a`, `Model.attachments`) or of one of its refs is a compile error, because the tables are `@:rubyNoEmit` and the Ruby model has no such method | `rails.RailsModelRefValuePolicy`; `compileExpr` in `RubyCompiler` calls `reject` for a field read, and the ref detection is `RailsTemplateRefPolicy.modelRef` | `test:rails-literal-escaping` negative fixtures (`InvalidRefValue*Main`) and the exact-Ruby check of refs passed to typed APIs (`ModelRefApiMain`) |
| Wording of the view-local helper compile errors (markup return, unknown return type, argument count, non-argument local, unsafe call) | Existing `rails.RailsViewHelperDiagnostics`; the checks and error positions stay in `RubyCompiler` | `test:components` negative view-helper fixtures and `test:snapshots` |
| Turbo/Turbo Streams/Hotwire lowering | `rails.RailsTurboCompiler` | `test:turbo`, `test:turbo-streams`, browser sentinel, snapshots |
| Controllers, lifecycle, params, flash/session/cookies | `rails.RailsControllersCompiler` | `test:action-controller-params`, todoapp request/browser tests, lifecycle diagnostic tests |
| ActiveRecord result conversion for typed projections and grouped counts | Existing `rails.RailsActiveRecordResultLowering` | `test:ruby-ast`, `test:active-record-model`, SQL string policy, snapshots, `test:negative -- rails_queries` |
| Typed queries: `Projection` and `Group` calls (`RailsQueryCalls`, `RailsQueryColumns`, `RailsQueryRows`), orders (`RailsQueryOrder`), Arel expressions and predicates (`RailsQueryExpressions`), and the missing-join check RHX2049 (`RailsQueryJoinCheck`) | Existing `rails.RailsQuery*` modules on the shared ref reader `rails.macros.QueryRefs`; `RubyCompiler` keeps the relation method dispatch | `test:active-record-model`, `rails-typed-queries-smoke.js` (positioned negative cases and a database run), snapshots |
| Cross-model association option checks: `inverseOf`, `source`, and a has-many/has-one `foreignKey` against the other model's metadata | Existing `rails.RailsAssociationValidator`; `RubyCompiler` calls it once per emitted model. Options of the declaring model stay in `rails.macros.ModelMacro` | `test:negative -- rails_models` and the extern targets of the `rails_model_shapes` snapshot |
| Model class-body shape: no forwarding `initialize` for a constructor that only calls `super`, the `# haxe column` type label (`Null<String>`), and leaving out a `belongs_to` `foreign_key:` equal to the key Rails derives | `rails.RailsModelShape`; `RubyCompiler` places the text it returns | the `rails_model_shapes` snapshot (a derived, a non-derived, and a `query_constraints` key), other snapshots |
| Haxe std types in Rails output: candidate registry, reference scan, pruning, load initializer, and the `reflaxe.*` diagnostic | Existing `rails.RailsStdSupport`; `RubyCompiler` keeps only candidate isolation and the end-of-compile call | `test:rails-std-support` (file set, Ruby and Rails eager-load execution, negative fixture) and the `rails_std_support` snapshot |
| Mailer classes and delivery lowering | `rails.RailsMailersCompiler` | `test:action-mailer`, mailer diagnostics, snapshots |
| Controller class macros: the `lifecycle` block (filters, `protect_from_forgery`, `rescue_from`), the legacy `@:beforeAction`/`@:afterAction`/`@:aroundAction`/`@:railsFilter` metadata, and the `beforeAction` coverage map of the strict required-filter check | Existing `rails.RailsControllerLifecycle`; `RubyCompiler` makes one `RailsControllerLifecycleDecl` record for each controller with `declaration`, and calls `lines`, `metadataLines`, and `isLifecycleField`. The required-filter check stays in the root and reads the record | `test:action-controller-params`, `test:devisehx-controller` (strict required-filter negative fixtures), `test:controller-generator`, snapshots |
| Job class macros: the `lifecycle` block and the legacy `@:queueAs`/`@:retryOn`/`@:discardOn` metadata | Existing `rails.RailsJobLifecycle`; `RubyCompiler` calls `lifecycleLines`, `metadataLines`, and `isLifecycleField` | `test:active-job` (generated job text and negative lifecycle fixtures), snapshots |
| Mailer class macros: the `lifecycle` block (`default`, the action and delivery callbacks, `rescue_from`) | New `rails.RailsMailerLifecycle` (haxe_ruby-5ef1.49); `RubyCompiler` calls `lines` and `isLifecycleField`. `rails.macros.MailerDsl` checks the references and headers before the markers reach the compiler | `test:action-mailer` (negative lifecycle fixtures and the Rails runtime callbacks/defaults test), snapshots (`action_mailer`, `rails_mailer_lifecycle`) |
| `rails.active_job.DeserializationError.raise(...)`: the `raise` in a `rescue` that Rails' constructor needs | Existing `rails.RailsActiveJobErrorLowering`; `RubyCompiler` passes the compiled message in and receives RubyAST | `test:active-job` (generated job text and the Rails discard tests), snapshots |
| Job class emission, methods, and typed enqueue lowering | `rails.RailsJobsCompiler` | `test:active-job`, snapshots |
| ActionCable connection `identifiers` block and its `identified_by` lines | Existing `rails.RailsCableConnectionIdentifiers`; `RubyCompiler` passes the two identifier rules in and calls `lines` and `isInternalField` | `test:action-cable`, snapshots |
| ActionCable channel/connection class emission and call lowering | `rails.RailsCableCompiler` | `test:action-cable`, browser/live smoke where relevant, snapshots |
| Special-call dispatch: which matcher may lower a call, and the core `Std`, `Reflect`, `Sys`, `StringTools`, `String`, and `Array` call lowerings | Existing `compiler.RubySpecialCalls`; the RailsHx call matchers stay in `RubyCompiler`, are passed in as function values, and move with their own slices | `test:snapshots` (including the `string_call_chain` and `array_call_chain` timeout guards), `test:examples-compile`, `test:differential`, `test:ruby-compiler-decomposition`, `test:ruby-ast-inventory` |
| Typed-literal, metadata, type-name, and symbol-literal readers shared by the root and the Rails services | Existing `compiler.RubyMetadataLiterals` and `ast.RubySymbolLiteral`; callers import the functions by name | Every gate that compiles: the helpers are on the path of all Rails and core lowering; `test:snapshots` proves byte-identical output |
| `@:railsRoutes` marker walk, route file text, route manifest, and the duplicate route-file check | Existing `rails.RailsRoutesCompiler`, which calls `RailsRoutesExtractor`, `RailsRoutesEmitter`, and `RailsRouteManifest`; `RubyCompiler` calls `reset` and `prepare` and keeps the owned-file writes | `test:routes-dsl`, `test:routes-generator`, the `rails_routes_dsl` and `todoapp_rails` snapshots, route parity dogfood |
| Migration options, typed operations, table and column checks, Ruby lines, and cross-migration order checks | Existing `rails.RailsMigrationsCompiler`; `RubyCompiler` calls `reset` and `prepare` and keeps the owned-file write | `test:migration-generator`, `test:migration-parser`, generated migration snapshots, `test:negative -- rails_migrations`, and real Rails rollback |
| Foreign keys of a model-derived migration, the replay of the Haxe migrations, names that only an earlier schema has, columns that a later migration adds, and `Backfill` | `rails.RailsMigrationModelKeys`, `rails.RailsMigrationModelTables`, `rails.RailsMigrationSchemaReplay` with `rails.RailsMigrationNameHistory` and `rails.RailsMigrationDefaultTypes`, and `rails.RailsMigrationBackfill`, all called by `RailsMigrationsCompiler`; `rails.RailsMigrationModelLoading` finds and loads the models that a migration names | `test:rails-model-contracts` (a real SQLite run up, down, and up again), the `rails_migration_keys` snapshot, `test:negative -- rails_migrations` |
| Migration rollback policy | Existing `rails.RailsMigrationSafety`, called by `RailsMigrationsCompiler` | `test:negative -- rails_migrations`, `test:migration-generator`, generated migration snapshots, and real Rails rollback |
| Rails tests DSL: the `@:railsTests` host, `@:test` methods, and their checks | Existing `rails.RailsTestDeclarations`; `RubyCompiler` lowers the bodies it returns | `test:template-test-generator`, generated Rails test snapshots, negative DSL diagnostics |
| Controller stores: `flash`, `session()`, and `cookies()` reads and writes with their Rails keys, and the readers of a request test | Existing `rails.RailsControllerStores`; `RubyCompiler` passes its expression compiler and printer | `test:action-controller-params`, `test:rails-test-helpers`, the `todoapp_rails` and `rails_test_helpers` snapshots |
| Test time: `rails.test.TimeTravel` | Existing `rails.RailsTestTimeLowering`, called by `rails.RailsTestAssertionLowering` | `test:rails-test-helpers` and the `rails_test_helpers` snapshot |
| Rails test helpers: the functions that the tests reach, also in Haxe base classes, the class and its test-only bases as `self` in its own file, and the variable, other-class, and name checks | Existing `rails.RailsTestHelpers`; `RubyCompiler` compiles the helpers it returns as private instance methods, asks it for the constant of the test class, and emits no file for a test-only base; `rails.RailsTestArtifacts.includes` reads the `@:railsTestInclude` modules of the class and the reached helpers | `test:template-test-generator` (RHX2026, RHX2027, RHX2030, an unreached helper, inherited helpers), the `todoapp_rails` and `rails_test_adapters` snapshots, `test:rails-integration` and `test:scaffold-cli` with `REQUIRE_RAILS=1` |
| Constructor code of controllers, mailers, jobs, channels, and cable connections, which Rails creates itself | `rails.RailsArtifactConstructors`; `RubyCompiler` calls `check` once in each artifact path. `RailsModelShape` shares its statement checks | The constructor rules of `test:action-controller-params`, `test:action-mailer`, `test:active-job`, and `test:action-cable` (RHX2029), `test:devisehx-controller`, snapshots |
| Test requests: `get`, `post`, `params`, and the `as` encoder | `rails.RailsTestRequestLowering`; `RubyCompiler` gives it its printers | `todoapp_rails` and `rails_test_adapters` snapshots, `test:todoapp-rails` |
| Rails test body lowering | `rails.RailsTestsCompiler` | Generated Rails test snapshots and the Rails test lanes |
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
  (`railsModelTableName`, `RailsColumnTypes.info`). The root passes them in
  as `RailsMigrationModelMetadata`, so the service has no dependency on the
  root. The functions that read model facts are instance methods; the rest
  stay static.
- `RailsColumnInfo` is now its own module because the root and the migration
  compiler both use it.
- The other five are small pure helpers with other users in the root:
  `hasMeta`, `quoteRubyStringForCode`, `unwrapTypedExpr`, `typedStringLiteral`,
  and `metadataStringLiteral`. The service first had private copies. The
  shared-helper slice below replaced all of them except
  `quoteRubyStringForCode`.

The measurement script walks the class members of `RubyCompiler.hx`, selects a
set by name, and reports references across the boundary in both directions.
Each later slice was measured again with that script before it moved.

The routes slice moves the `@:railsRoutes` marker walk into
`RailsRoutesCompiler`: the `routes` field checks, the `RouteDecl` and
`RouteTarget` marker readers, the literal readers, the route file text, the
manifest call, and the duplicate route-file registry. The move is mechanical
and the generated routes, manifest, and diagnostics are byte-identical.

- The slice was 11 functions and 434 lines.
- The root called two slice functions, `railsRoutesField` and
  `railsRouteDecls`, both from `emitRailsRoutesArtifact`. The root now calls
  `reset` and `prepare`, and keeps `normalizeGeneratedText` and the two
  owned-file writes.
- The slice called two root members, `unwrapTypedExpr` and `staticCallInfo`.
  Both are pure. No model metadata is needed, so the constructor takes no
  argument.
- The root no longer imports `RailsRouteDecl`, `RailsRouteTarget`,
  `RailsRouteManifest`, `RailsRoutesExtractor`, or `RailsRoutesEmitter`. The
  guard rejects their return.

The Rails test slice moves the reading of `@:railsTest` declarations into
`RailsTestDeclarations`: the `@:railsTests` host, the `@:test` methods, and
the description checks. The function text and the diagnostics are unchanged,
and the root lowers the bodies that the service returns. The same slice adds
`RailsTestHelpers` (haxe_ruby-5ef1.40): the functions that the tests reach
become private methods of the generated test class, and the root asks the
service for the constant of the test class, which is `self` in its own file.
Eight functions and the `RailsTestDecl` typedef left the root, and the
ceilings moved down.

The inherited-helper slice (haxe_ruby-5ef1.47) extends `RailsTestHelpers`
to the Haxe base classes of a test class and moves the include scan
(`railsTestIncludes`) to `RailsTestArtifacts.includes`, so it also reads the
reached base helpers. The constructor slice (haxe_ruby-5ef1.48) adds
`RailsArtifactConstructors`, which reports the constructor code of the
artifacts that Rails creates itself; the root calls it with one line in each
artifact path. The generated text of every existing fixture is unchanged,
one function left the root, and the ceilings moved down.

The shared-helper slice removes the private copies that the routes slice
would otherwise have added again. `compiler.RubyMetadataLiterals` holds
`unwrapTypedExpr`, `typedStringLiteral`, `metadataStringLiteral`, `hasMeta`,
`metaStringValue`, `metaStringParam`, `fullTypeName`, and `staticCallInfo`.
`ast.RubySymbolLiteral` holds `rubySymbolLiteral` and its identifier checks.
The function text is the root text, unchanged. The modules are not in the
`rails` package because the core lowering uses the same helpers.

- The root deleted its 12 copies and imports the functions by name, so its
  call sites are unchanged.
- `RailsMigrationsCompiler` and `RailsRoutesCompiler` deleted their copies.
- `RailsTestArtifacts` and `RailsMailerPreviewArtifacts` deleted
  `metadataStringParam` and `fullTypeName`. They import `metaStringParam`
  under the old local name.
- `RailsCallArgumentPlan`, `RailsMigrationSafety`,
  `RailsTemplateExpressionLowering`, `RailsTemplateStatementPolicy`, and
  `RailsTemplateSinkPolicy` deleted five identical `unwrap` functions. They
  import `unwrapTypedExpr` under the name `unwrap`.
- Copies that stay: `quoteRubyStringForCode` (a one-line call of
  `RubyStringLiteral.quote`) in the root and in `RailsMigrationsCompiler`;
  `isSafeRubyConstantPath` in the root and in `RailsJobLifecycle`; the
  `RailsCallArgumentPlan.fullTypeName(classType)` variant, which has a
  different signature; the stricter `rubySymbolLiteral` of
  `RailsRoutesEmitter`; and the symbol rule inside `RubyASTPrinter`.

The declaration slice moves two declaration DSLs. Both are mechanical moves
with byte-identical output and diagnostics.

- `RailsJobLifecycle` holds the job `lifecycle` block and the legacy job
  metadata: 14 functions and 219 lines. The root called three of them, all
  from `compileRailsJobImpl`. The slice called `unwrapTypedExpr`,
  `fullTypeName`, `metaStringValue`, and `rubySymbolLiteral`, which are now
  shared, and `isSafeRubyConstantPath`, a one-line check that it copies. The
  module is static and has no state.
- `RailsCableConnectionIdentifiers` holds the connection `identifiers` block:
  6 functions and 72 lines. The root called two of them, both from
  `compileRailsCableConnectionImpl`. The slice called two root members that
  connection method bodies also use: `isActionCableConnectionIdentifierType`
  and `actionCableConnectionIdentifierName`. The second one can print an
  expression, so it stays in the root. The root passes both in as
  `RailsCableConnectionIdentifierFacts`.

The controller lifecycle slice moves the controller `lifecycle` block, the
legacy filter metadata, and the `beforeAction` coverage map into
`RailsControllerLifecycle`: 24 root functions and 389 lines. Output and
diagnostics are byte-identical.

- **Coupling before the move.** The 13 parsing and line functions had six
  entry points: `compileRailsControllerImpl` called
  `railsControllerLifecycleLines` and `isRailsControllerLifecycleField`, and
  `protectedControllerFiltersByAction` called four parsing functions. They
  called two root functions, `railsControllerForgeryProtectionOptions` and
  `isRubyBangOrPredicateMethodName`. Both are pure and had no other caller.
- **Coupling of the moved set.** The slice adds those two functions,
  `protectedControllerFiltersByAction`, and the eight functions of the legacy
  filter metadata. That set has four entry points: three from
  `compileRailsControllerImpl` and one from
  `validateRequiredControllerFilters`. It calls one root function,
  `metadataValueCode`, which model validations and other class macros also
  use. The root passes it in as `RailsControllerLifecycleFacts`.
- **The typed record.** `RailsControllerLifecycle.declaration` makes one
  `RailsControllerLifecycleDecl` for each controller. It holds the `lifecycle`
  field and gives each declaration as a `RailsControllerLifecycleEntry`
  (kind, method, `only`, `except`, exceptions, forgery strategy, `prepend`,
  and source position). The line emitter reads it through `each`. The strict
  required-filter check, which stays in the root because it walks method
  bodies, reads it through `protectedFiltersByAction`.
- **Diagnostic order.** A compile error stops the compilation, so the first
  error must not change. The record reads each entry the first time a caller
  asks for it and keeps the result. In strict mode the coverage check reads
  all entries before the field-shape checks, as before. Without strict mode
  the field-shape checks run first and each entry is read immediately before
  its own line check, as before.
- The messages that used a `$name` reference now use `+`. The text is the
  same.

The special-call slice (bead `haxe_ruby-0yfx.3`) replaces the first-match
chain in `compileSpecialCall` (29 matchers and a final `switch` on the owner)
with the 31-row table in `RubySpecialCalls`. Generated output and diagnostics
are byte-identical.

- **The key.** A call is looked up by the Ruby name of an identifier or field
  callee (`__ruby__`, `__is__`), the Haxe field name, and for a static
  function the owner path, the last segment of the owner path (abstract
  `X_Impl_` classes in any package), and the field name on any owner. Three
  matchers key on metadata and are offered every call: `@:rubyExtensionExpr`,
  `@:rubyPatch`, and the `@:railsActionCable*` field metadata.
- **First match.** The rows keep the order of the old chain, a call tries its
  candidates in row order, and every matcher keeps its own guard. The keys
  only skip rows that cannot accept the call, so a call that two rows could
  claim still goes to the earlier row. The module comment lists the overlaps.
- **No lowering before a decision.** The Array matcher, both ActiveStorage
  attachment matchers, and the Minitest assertions lowered a subtree before
  they declined or chose a form. They now lower only after the decision.
  `compileExpr` also no longer offers a field call to the table a second time
  after `compileSpecialExpr` has declined it.
- **What moved.** The table, the core matchers, and `isStringFieldAccess`
  moved to `RubySpecialCalls`; `fieldAccessRawName` moved to
  `RubyMetadataLiterals`; the `rails.test.Dsl` diagnostic moved to
  `RailsTestAssertionLowering`. The RailsHx matchers stay in the root because
  they share ActiveRecord, template, and callable helpers with other root
  lowerings.

Bead `haxe_ruby-0yfx.1` covers the slices that never call expression
lowering: migrations, routes, and the declaration DSLs (job lifecycle, cable
connection identifiers, controller lifecycle). All of them are now in focused
modules, so the extraction work of that bead is complete. The slices below
call expression lowering or share root rules, and belong to later work,
tracked in `haxe_ruby-0yfx.7`.

## Remaining Slices By Measured Coupling

These slices, and the target modules in the table above that do not exist yet
(`RailsTemplatesCompiler`, `RailsTurboCompiler`, `RailsControllersCompiler`,
`RailsActiveRecordCompiler`, `RailsMailersCompiler`, `RailsJobsCompiler`,
`RailsCableCompiler`, `RailsTestsCompiler`, and the companion registry), are
tracked in `haxe_ruby-0yfx.7`.

- **The required-filter check:** `validateRequiredControllerFilters` and
  `requiredControllerFilter` stay in the root. They walk method bodies and
  call `staticFieldInfo`, `extensionStringLiteral`, and
  `validateRubyMethodName`, which other root lowerings share.
- **The ActionCable identifier rules:** `actionCableConnectionIdentifierName`
  and its owner checks can follow `RailsCableConnectionIdentifiers` when the
  cable call lowering moves, because that function prints an expression.
- The Turbo, ActionView/HHX, controller, ActiveRecord, mailer, and test
  slices in the Extraction Order list all call expression lowering. Measure
  each one again before a move.

## Dependency And Root-Growth Guard

Run `npm run test:ruby-compiler-decomposition` to enforce the extraction
boundary. The guard requires the documented service modules and typed root
delegation, rejects any Rails service dependency back on `RubyCompiler`, blocks
reintroduction of moved helpers, and caps both root lines and root function
count near the post-extraction values. The current ceilings are 8,050 lines
and 487 functions. The same guard enforces the one-way, no-raw/no-printer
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

The slices after it lowered the root as follows. The guard requires the
contract of each new module and blocks every moved function from the root.

| Slice | Root lines | Root functions |
| --- | --- | --- |
| Before | 10,833 | 643 |
| Routes (`RailsRoutesCompiler`) | 10,351 | 632 |
| Shared helpers (`RubyMetadataLiterals`, `RubySymbolLiteral`) | 10,267 | 620 |
| Job lifecycle and cable identifiers | 9,962 | 600 |
| Fixes after those slices (no extraction) | 9,957 | 598 |
| Controller lifecycle (`RailsControllerLifecycle`) | 9,571 | 574 |
| Fixes after that slice (no extraction) | 9,527 | 570 |
| Special-call table (`RubySpecialCalls`) | 9,151 | 558 |
| Fixes after that slice (no extraction) | 9,111 | 552 |
| Declaration AST nodes and structural attachment values (no extraction) | 9,064 | 551 |
| Character loops (`RubyStringLoopLowering`) merged with the declaration nodes | 9,061 | 550 |
| Reflection metadata reach (`RubyReflectionReach`) | 9,055 | 549 |
| Local naming rules (`RubyLocalNames`) | 9,032 | 548 |
| Lambda parameter naming and one block/lambda renderer | 9,020 | 547 |
| Block text printing moved to `RubyASTPrinter` | 9,008 | 546 |
| Concern class methods and dynamic-method accessors (`RubyDynamicMethods`) | 8,988 | 543 |
| Int text proof (`RubyIntegerProof`) | 8,984 | 543 |
| Test declarations and helpers (`RailsTestDeclarations`, `RailsTestHelpers`) with the Int text proof | 8,816 | 535 |
| Private artifact variables (`RailsActionVisibility.memberLines`) and typed mailer lifecycle | 8,768 | 534 |
| Core method values from the call lowering (`RubySpecialCalls.methodValue`) | 8,766 | 534 |
| The list of files to write (`RubyWritePlan.of`) | 8,740 | 534 |
| Controller stores (`RailsControllerStores`) and the permit list (`RailsStrongParams`), after later slices | 8,050 | 487 |
| Model column types (`RailsColumnTypes`) and `<fields_for>` (`RailsFieldsFor`) | 7,919 | 476 |
| Records in a keyword (`compiler.RubyKeywordRecords`), and `create` as an ordinary `@:rubyKwargs` call | 7,909 | 475 |

The guard also rejects a private copy of a shared helper in any Rails
service, and it requires the shared helpers to stay pure: no diagnostics, no
static mutable state, and no dependency on the root.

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
