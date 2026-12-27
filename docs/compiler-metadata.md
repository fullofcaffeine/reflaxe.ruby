# RubyHx And RailsHx Compiler Metadata

This is the canonical index for target-specific metadata understood by the
RubyHx compiler and RailsHx macro/compiler layers. Metadata is part of the
public authoring contract: each public entry below states where it is valid,
what arguments it accepts, how it changes generated Ruby/Rails artifacts, and
which safety boundary it carries.

Haxe's built-in `@:native("RubyName")` remains the supported way to map a Haxe
type or field to an existing Ruby constant or method name. On methods, RubyHx
accepts normal identifiers, predicate/bang/writer suffixes, and supported Ruby
operators. On fields inside a `@:rubyKwargs` carrier, the value must be a plain
Ruby keyword identifier because it also becomes a local binding in Haxe-owned
definitions. On a class, an
interface, or an enum that is not `extern`, `@:native("Billing::Invoice")` says
where Ruby defines the type: the class `Invoice` in the module `Billing`, in the
file `billing/invoice.rb`. Ruby gets the name without `_`, as for a Haxe type:
`@:native("Step_One")` defines `StepOne`. RubyHx does not
define a separate `@:rubyName` alias. Other Haxe-owned metadata such as
`@:build`, `@:autoBuild`, `@:from`, and `@:to` keeps its normal Haxe meaning;
this reference covers the target-specific `@:ruby*` and `@:rails*` contracts.

The coverage gate scans the compiler and macro sources so a newly recognized
target metadata token cannot land without appearing in this reference:

```bash
npm run test:compiler-metadata-docs
```

## Ruby Call And Dependency Metadata

| Metadata | Valid on / arguments | Compiler contract | Boundary and diagnostics |
| --- | --- | --- | --- |
| `@:rubyRequire("feature")` | Any used type; exactly one non-empty string literal; repeatable. | Registers a deduplicated, sorted `require "feature"` in the generated module/run prelude when the annotated type is used. | Models Ruby/std/gem load ownership explicitly. Missing or non-string arguments are compile errors. It does not install the library. |
| `@:rubyRequireRelative("path")` | Any used type; exactly one non-empty string literal; repeatable. | Registers a deduplicated, sorted `require_relative "path"`. | Use only for a checked packaged/local companion artifact. The path is emitted as declared; this is not a filesystem-existence macro. |
| `@:rubyKwargs` | A non-dynamic method; no metadata arguments. Its required typed anonymous-object/typedef carrier is final, or immediately precedes a `@:rubyBlockArg` callback. Optionality belongs on carrier fields with `@:optional`, not on the carrier parameter. | Removes the positional carrier on calls and Haxe-owned definitions. Inline literals emit direct keywords; stored/arbitrary carriers are projected through the declared schema with single evaluation. Required fields become required Ruby keywords. Optional fields use a checked `**optional_keywords` bucket so omission remains distinct from explicit `nil`; the Haxe string-key carrier is rebuilt only when the body uses it as a value. Field names follow Ruby naming or field-level `@:native`. Overrides/interfaces inherit one effective ABI; a captured method gets a positional-to-keyword adapter only at method-value creation. | Invalid placement/carrier types, malformed/duplicate keyword names, optional carrier parameters, undeclared inline fields, and conflicting inherited shapes fail closed. Structurally wider stored values are narrowed to the declared schema. Required/optional fields and value types remain Haxe-checked. Do not replace the carrier with `Dynamic`. |
| `@:rubyBlockYieldsMore` | A `@:rubyBlockArg` method of an extern whose Ruby method yields values that the Haxe callback does not take; no metadata arguments. | A Ruby block ignores such values, and a stored Haxe function, which is a lambda, raises ArgumentError. The call passes a lambda that drops them and calls the function without arguments. | Only for a callback without parameters. |
| `@:rubyBlockArg` | A non-dynamic method; no metadata arguments. The final Haxe parameter is a precise function type. The marker belongs on the called method, not the callback value. | Removes the function from positional arguments. Tail-safe inline functions emit native blocks; stored/nullable callbacks and inline callbacks with non-tail `return` use Ruby `&callback`/`&lambda`. Haxe-owned definitions emit `yield` for required direct-only use and `&block` plus `.call` for optional/escaping use. Overrides/interfaces inherit the contract; method values adapt their final positional callback back to `&block`, with effectful receivers evaluated once. | Invalid placement, a non-function final parameter, or an incompatible inherited/interface ABI fails at the declaration. Required captured blocks reject missing Ruby-origin blocks. Ruby-owned APIs retain their own lifecycle/`ensure`; this marker preserves that behavior but does not manufacture cleanup. |
| `@:rubyEnumerable` | An extern class with an `iterator()` method; no arguments. Subclasses inherit it. | States that the Ruby value has `each`, and that `each` visits the elements that `length` and `[index]` give, in that order. A Haxe `for` over a value of the class emits `value.each do \|x\| ... end` in place of the `HXRuby.iterator` bridge and its `while`; a comprehension that collects one value for each element emits `value.map { \|x\| ... }`. `break`, `continue` and `return` become Ruby `break`, `next` and `return`. `rails.active_record.Relation` carries it. | A non-extern class or a metadata argument is a compile error at the marker. Do not mark a type whose `each` and index reads can differ, or whose Haxe `iterator()` is real Ruby code. A loop whose body names the iterator keeps the bridge. |

When `@:rubyKwargs` and `@:rubyBlockArg` appear together, declare positional
arguments first, then the typed keyword object, then the typed callback. The
compiler peels the block and keyword object into ordinary Ruby syntax:

```haxe
@:rubyKwargs
@:rubyBlockArg
public static function subscribe<T>(name:String, options:{once:Bool}, block:String->T):T;
```

```ruby
subscribe("events", once: true) do |value|
  # typed callback body
end
```

An inline Haxe `function` is therefore the authoring representation of an
inline Ruby block. A named/stored Haxe function is compiled as a Ruby lambda and
forwarded with `&` so its declared arity is preserved:

```haxe
var handler = function(value:String):Int return value.length;
NativeApi.subscribe("events", {once: true}, handler);
```

```ruby
handler = ->(value) { value.length }
NativeApi.subscribe("events", once: true, &handler)
```

See [Ruby callable and method ABI](ruby-callable-abi.md) for optional blocks,
callback-local return semantics, definition-side `yield`/capture policy,
method-value and inheritance rules, rest/splat boundaries, diagnostics, and the
required verification matrix.

No metadata is needed for rest arguments. A final `haxe.Rest<T>` parameter is
the typed Haxe contract for Ruby `*args`, and a Haxe spread call such as
`visit(...values)` emits `visit(*values)`. Because Haxe requires `Rest` to be
final while keyword/block carriers occupy their own trailing positions, RubyHx
rejects a declaration that combines `Rest` with `@:rubyKwargs` or
`@:rubyBlockArg`; use a narrow typed facade for such a native Ruby API instead
of weakening the signature.

## Ruby Extension And Module Metadata

| Metadata | Valid on / arguments | Compiler contract | Boundary and diagnostics |
| --- | --- | --- | --- |
| `@:rubyMixin({module: "Ruby::Module"})` | An extern contract class; object with a literal `module` constant path. A literal string is also accepted by the compiler. | Names the existing Ruby module represented by the typed contract. It is consumed by include/extend/prepend metadata and is not emitted as a Haxe class implementation. | Use typed fields for known module methods. Invalid/unresolvable contracts fail during the extension build macro. |
| `@:rubyInclude(ContractType)` | A target class; one class/interface type path. | Injects public contract instance members for Haxe completion/type checking and emits Ruby `include ModuleName`. | Colliding members are rejected unless the existing target member explicitly uses `@:rubyExtensionOverride`. |
| `@:rubyPrepend(ContractType)` | A target class; one class/interface type path. | Injects public contract instance members and emits Ruby `prepend ModuleName`. | Prepend changes Ruby method lookup order; choose it only when that override order is intentional. Collision rules match include. |
| `@:rubyExtend(ContractType)` | A target class; one class/interface type path. | Injects typed static members and emits Ruby `extend ModuleName`. For a Haxe-owned `@:rubyModule`, its instance methods become class methods on the receiver. | The contract must resolve to a class/interface; invalid paths or member collisions are compile errors. |
| `@:rubyExtensionOverride` | A target field that intentionally already owns a member injected by include/prepend/extend. | Acknowledges the collision and keeps the explicit target field instead of injecting the contract field. | This is narrow collision authority, not a general override switch. Put it only on the conflicting field and test the Ruby lookup behavior. |
| `@:rubyPatch(ReceiverType)` | An extern class; one receiver type. Public methods must be static and take that receiver as argument one. | Makes the class a typed Haxe `using` contract. Calls erase the helper receiver argument and emit direct patched-receiver dispatch. | Non-extern contracts, non-static fields, non-functions, and methods without the explicit receiver are compile errors. Use for already-installed monkey patches, not to apply patches. |
| `@:rubyModule("Ruby::Module")` | A Haxe-owned non-extern class; one literal Ruby constant path. | Emits a normal Ruby `module`; Haxe instance methods become module instance methods. It can be consumed by include/extend metadata. | Constructors are forbidden because Ruby modules are not instantiated. Generated output remains a real Ruby module, not a wrapper class. |
| `@:rubyConcern("Ruby::Concern")` | A Haxe-owned non-extern class; one literal Ruby constant path. | Emits a Ruby module with `extend ActiveSupport::Concern`; static Haxe methods are emitted inside `class_methods do`. Adds the ActiveSupport concern require. | Constructors are forbidden. Use only when the runtime really owns ActiveSupport::Concern semantics; plain Ruby modules should use `@:rubyModule`. |

The full extension workflow, examples, generated shapes, and adoption guidance
live in [Ruby extension interop](ruby-extension-interop.md).

## Ruby Erasure And Escape Metadata

| Metadata | Valid on / arguments | Compiler contract | Boundary and diagnostics |
| --- | --- | --- | --- |
| `@:rubyNoEmit` | A type with no arguments. Also a static variable of a `@:railsModel` class. | Keeps the Haxe type available to macros/type checking but emits no Ruby artifact for it. On a model static variable, the model emits no accessor for it; `ModelMacro` marks its ref tables (`fields`, `f`, `associations`, `a`, `attachments`) this way. Every other static variable of a model becomes a class-level accessor; a Ruby name that `ActiveRecord::Base` already has as a class method (`limit`, `count`, `where`) is a compile error, because the accessor would replace that method. | It cannot also own Rails artifact metadata such as model/controller/template/migration. A class or enum with no external Ruby constant is valid in type annotations, typed null references, macros and inlined code. In both profiles the compiler rejects uses that would name the missing constant, including static members, constructors, reflection, type tests, checked casts and typed catches. An erased extern also needs `@:native` to name an existing Ruby constant. Erased marker interfaces have no Ruby include or file to load. The field form has an effect on model static variables only. |
| `@:rubyAllowRaw` | The smallest class/module/abstract implementation that must contain `untyped __ruby__(...)`, or an internal `@:rubyNoEmit` companion facade carrying `@:rubyExtensionExpr`; no arguments. | Grants narrowly scoped raw-Ruby authority to that source module or checked compiler-erased carrier. | Raw calls still require constant source strings; extension carriers require literal/constant templates and checked placeholders. This is an audited escape hatch, not permission for generated app contracts or app-level dynamic code. Prefer typed externs/compiler lowerings. |
| `@:rubyAllowUntyped("reason")` | One expression, local variable, field, typedef, enum, or abstract of the app; one string that is not empty. Not a class. | Allows a use of `Dynamic`, `Any`, `cast`, `untyped`, `Reflect` or `js.Syntax.code` there under `-D reflaxe_ruby_strict_types`. On a declaration it also covers the uses of the declared value. It has no effect on the generated code. | Without a reason it is an error (`RHX2048`) and allows nothing. Prefer a typed extern or one function that returns a precise type. See [Strict Types For App Code](strict-types.md). |

## Rails Artifact Metadata

These entries are public RailsHx authoring contracts. They are active only in a
Rails build and normally materialize standard Rails files/constructs rather
than Haxe runtime shells.

| Metadata | Placement / arguments | Generated or validation contract |
| --- | --- | --- |
| `@:railsApplicationController` | Application controller class; no arguments. | Emits the Rails application-controller artifact/superclass contract used by generated controllers. |
| `@:railsController` | Haxe-owned controller class; no arguments. | Emits an ActionController subclass at the Rails-native path and consumes the typed lifecycle/render/params DSL. `static final lifecycle` is optional. Rails creates the controller, so no constructor is emitted: constructor code or an instance variable's initial value is a compile error (RHX2029) that points at a `beforeAction` callback. The same holds for `@:railsApplicationController`, `@:railsMailer` (a `beforeAction` callback of its `MailerDsl` lifecycle), `@:railsJob` (`perform`), `@:railsChannel` (`subscribed()`), and `@:railsCableConnection` (`connect()`). |
| `@:railsExternalController("Ruby::Controller")` | Extern/adoption controller contract; literal existing Ruby constant. | Lets typed route declarations target a Rails-owned controller without regenerating it. |
| `@:railsModel` / `@:railsModel("table_name")` | ActiveRecord model class; optional literal table name. Give the name: without it RailsHx adds an `s` to the class name, and Rails can have another plural (`RHX2050`). | Emits the model, registers schema/field refs, and supplies checked model metadata to queries, params, routes, migrations, tests, and attachments. On an `extern class` it is a Rails-owned model contract: the same typed columns, field refs, relations, and association refs, with no emitted Ruby and no manifest entry. A method body, field initial value, callback, validation, enum, or scope on that contract is a compile error that names the mode. See [Rails-owned models](railshx-gradual-adoption.md#rails-owned-models). |
| `@:railsTimestamps` | Model class; no arguments. | Adds typed/generated `created_at` and `updated_at` ownership to the model registry. A migration that names the model in `models` writes `t.timestamps`. Declare `createdAt` and `updatedAt` as `@:railsColumn` fields to read them; the migration does not write them twice. |
| `@:railsColumn` / `@:railsColumn({...})` | Model field. Options are a checked literal object (`primaryKey`, `index`, `dbType`, `precision`, `scale`, `defaultValue`). | Registers a typed database column and generated field ref; invalid option names/types/defaults fail compilation. Without `dbType`, a migration takes the column type from the Haxe type; see [Column types](railshx-query-guide.md#column-types). |
| `@:acceptsNestedAttributes` / `@:acceptsNestedAttributes({...})` | An association field of a `@:railsModel` that is not polymorphic. Options are literals: `allowDestroy: Bool`, `rejectIf: "allBlank"` or the name of a method of the model, `limit: Int` (`@:hasMany` only), `updateOnly: Bool` (not on `@:hasMany`), or only `external: true`. | Emits `accepts_nested_attributes_for :name, ...`, and gives `create`, `build` and `update` the typed `nameAttributes`. With `external: true` Ruby code of the app has that line, and nothing is emitted. Another place, an unknown option, or an option without effect fails compilation. See [Nested attributes](railshx-query-guide.md#nested-attributes). |
| `@:rubyKeywordRecords` | A field of a `@:rubyKwargs` carrier whose type is a structure or an array of structures; no arguments. `ModelMacro` writes it for nested attributes. | The keys of each record get their Ruby names: `cards_attributes: [{assigned_to: "Ada"}]`. Without it, a structure in a keyword keeps its Haxe names as text keys. |
| `@:railsExternalAttribute` | Precisely typed instance field on a `@:railsModel`; no arguments. Use field-level `@:native` when the Ruby writer name differs. | Adds a gem/framework-owned virtual attribute to typed create/build/update carriers without emitting a column, accessor, schema entry, or migration. It cannot also be a column/association and cannot use `Dynamic`; the declared runtime owner must actually provide the Ruby reader/writer. |
| `@:railsEnum` / `@:railsEnum({...})` | A `@:railsColumn` model field. On a field typed as a String-backed `enum abstract`: no arguments, or `{values: {name: stored, ...}, validate: Bool}`. On a `String` or `Int` field: a non-empty `{name: value}` object of same-kind String or Int literals. | Emits the Rails `enum :field, {...}` declaration. With an enum abstract the names come from the type, the Haxe attribute is closed (`where`, comparisons, exhaustive `switch`), and a duplicate value, an Int-backed abstract, a `values` mapping that does not match the type, or a default outside the stored values fails compilation. The literal form validates the Haxe field/value kind. See [Enum columns](railshx-query-guide.md#enum-columns). |
| `@:broadcastsRefreshes` | A `@:railsModel` class, a `@:belongsTo` or `@:hasOne` field, or an instance method without arguments that returns `rails.turbo.StreamName`. | Emits `broadcasts_refreshes`, `broadcasts_refreshes_to :board`, or `broadcasts_refreshes_to :method_name`. Another place, an argument, and another return type fail the compile. |
| `@:railsCallback("after_commit")` | Model method; one supported Rails callback name literal. | Emits the corresponding model callback registration with a typed method reference. Unknown callback names fail compilation. `after_create_commit`, `after_update_commit`, `after_destroy_commit`, and `after_save_commit` run after the transaction commits, so they are the place to enqueue a job. `@:railsCallback("after_initialize")` is where code from a model constructor belongs: a constructor may only call `super` with its own arguments (RHX2028), because Active Record builds a loaded row without `initialize`. |
| `@:validate` | Instance method without arguments on a `@:railsModel`; no metadata arguments. | Emits `validate :method_name`. The method adds errors with `errors(this).add(Todo.f.title, "...")` from `rails.active_record.ModelErrors`. A method with arguments, a static method, or metadata arguments fail compilation. |
| `@:railsScope` | Static model method with a Relation-compatible body. | Emits an ActiveRecord `scope`; an optional compiler-derived name follows Ruby naming. Arguments remain typed. |
| `@:railsDefaultScope` | Zero-argument static model method. | Emits `default_scope` from the typed relation expression; methods with arguments are rejected. |
| `@:railsMigration({...})` | Migration declaration class; checked options such as typed `models` and `knownModels`. | Materializes a timestamped Rails migration and validates table/column/association operation ordering against known model state. |
| `@:railsRoutes` | Routes declaration class; no arguments. | Consumes the legal Haxe routes DSL and emits `config/routes.rb` plus the checked route manifest/helper contract. |
| `@:railsRoutePath("/todos/:id")` | Generated route-helper extern method; the path pattern of the route without its format suffix. | Written by `hxruby:gen:routes`; do not write it by hand. The compiler passes the arguments by name when the pattern starts with an optional segment, as in `(/:locale)/notes/:id`. The HHX URL check reads it to decide whether the helper can return exactly `/`; see [The Host Of A URL](railshx-typed-views.md#the-host-of-a-url). Without it the compiler assumes that the helper can. |
| `@:get("/todos/:id")`, `@:post(...)`, `@:put(...)`, `@:patch(...)`, `@:delete(...)` | A static function without a body in a class that implements `rails.routing.JsonApi`; one literal path of the app. | The browser build gets a function that sends the request. The Ruby build compares it with the routes and the action; see [The Client](railshx-json-guide.md#the-client). |
| `@:railsJsonRequest(method, path, body)` | Internal mark that the `JsonApi` macro puts on each function in the Ruby build. | `RailsJsonApis` reads the request from it. Do not write it by hand. |
| `@:railsTexts`, `@:railsText("todos.index.title")`, `@:railsTextGroup("todos.index")`, `@:railsTextFormat("short")` | The generated extern classes of a locale file, their text methods, the variables for a level, and the names under `date.formats` and `time.formats`. | Written by `hxruby:translations`; do not write them by hand. A call of a text emits `t("todos.index.title", ...)`, and a level has no value. See [Typed Translations](railshx-translations-guide.md). |
| `@:railsTemplate("path")` | View/template class; one safe literal Rails template path. | Owns the Rails template artifact path. Paths are literal-only and validated; external Rails-owned templates use typed `Template.existing/external` APIs instead. |
| `@:railsTemplateAst("method")` | A `@:railsTemplate` class; one literal method name. Optional when the class has a static HHX method with the name `render`. | Runs typed Rails HHX rewriting on that method before Ruby/ERB lowering. The method must exist and satisfy the typed HTML-node contract. |
| `@:railsDomTargets(target, ...)` | RailsHx-owned `@:railsTemplateAst` view; one or more compile-time String tokens. | Proves each declared token appears as a static `id` in that view's structural HHX tree. Missing or dynamic ids fail closed; Rails-owned ERB uses `StreamTarget.existing(template, target)` instead. |
| `@:railsAllowRawErb` | Rails-owned migration/interop template only; no arguments. | Permits the otherwise-rejected raw ERB path. It requires an explicit gap rationale/follow-up and is forbidden in canonical RailsHx-owned authoring. |
| `@:railsMailer` | ActionMailer class; no arguments. | Emits an ActionMailer-native class and lowers typed mail actions/templates. An optional `static final lifecycle = { defaults({...}); beforeAction(...); afterAction(...); aroundAction(...); beforeDeliver(...); rescueFrom(...); }` (`rails.macros.MailerDsl`) lowers to `default` and the callback class macros; references and header keys are checked at compile time (RHX2031, RHX2032). See [Lifecycle callbacks and defaults](railshx-action-mailer-guide.md#lifecycle-callbacks-and-defaults). |
| `@:railsMailerParams(ParamsType)` | `@:railsMailer` class; one non-empty typedef/anonymous object type. | Generates typed parameter accessors and validates params usage; duplicate or non-type arguments fail compilation. |
| `@:railsMailerPreview` | Preview class; no arguments. | Emits a Rails mailer preview artifact at the conventional test path. The preview of a mailer in a namespace has the same namespace. |
| `@:railsMailerSuperclass("Ruby::Mailer")` | Typed companion/extern mailer contract; one literal Ruby superclass. | Reuses an existing framework/gem-owned mailer superclass without core package-name special cases. |
| `@:railsJob` | ActiveJob class with an instance `perform(...)` method. | Emits an ActiveJob subclass and validates/lower typed retry/discard lifecycle declarations. Missing `perform` is rejected. A class without this metadata that extends `rails.active_job.Base` is a parent for other jobs and needs no `perform`. |
| `@:railsChannel` | ActionCable channel class with `subscribed()`. | Emits an ActionCable channel and lowers typed params/stream contracts. Missing required lifecycle methods are rejected. |
| `@:hotwireContract` | Concrete declaration class with private static final `stream`, `target`, and explicitly typed `row:Template<TLocals>` fields. | Consumes those declaration-only fields and generates inline `streamName():StreamName<TLocals>`, `streamTarget():StreamTarget`, and `rowTemplate():Template<TLocals>` accessors. Haxe `Dynamic`/`Any` sources or locals, missing fields, incompatible types, and generated-name collisions fail closed; locals mapping stays explicit, while the owning HHX/ERB view proves target existence separately. |
| `@:hotwireHooks` | Browser-safe concrete declaration class with explicitly typed private static final `stream`, `target`, and `ready` compile-time String tokens. | Generates typed inline `streamName()`, `targetId()`, `targetSelector()`, and `readySelector()` accessors for client code and Playwright exports. Readiness stays explicit because it cannot be inferred from a stream name or DOM target; target ids must use the selector-safe identifier subset, and missing, imprecise, dynamic, or colliding declarations fail closed. |
| `@:railsCableConnection` | ActionCable connection class with `connect()` and typed identifier declaration. | Emits `ApplicationCable::Connection`; missing `connect` or identifier host is rejected. |
| `@:railsTest("path")` | Rails test/spec declaration class; safe literal output path. | Materializes a Rails-native test artifact instead of a runtime Haxe class. Each function of the class that a test reaches, static or instance, becomes a private method below the tests, called as `self.name(...)`; a function that no test reaches is not emitted. The same holds for a function that the class inherits from a Haxe base class, the nearest override first; a base that extends a `rails.test` class gets no Ruby class of its own. A variable of the class or of a base is an instance variable of the test. A variable with an initial value or with a name that Rails uses (RHX2026), a helper of another test class (RHX2027), or two reached functions with one Ruby name or a `super` call (RHX2030) fails to compile. |
| `@:railsChannelTest(ChannelType)` | `@:railsTest` class extending `rails.test.ChannelTestCase`; one typed `@:railsChannel` owner. | Emits `ActionCable::Channel::TestCase` with Rails' native `tests ChannelType` binding. |
| `@:railsConnectionTest(ConnectionType)` | `@:railsTest` class extending `rails.test.ConnectionTestCase`; one typed `@:railsCableConnection` owner. | Emits `ActionCable::Connection::TestCase` with Rails' native `tests ConnectionType` binding. |
| `@:railsActionCableTestSubscribe` | Internal `ChannelTestCase.subscribe` facade method. | Marks the narrow compiler boundary that converts typed Haxe record fields to Rails snake_case subscription keys. |
| `@:railsActionCableTestConnect` | Internal `ConnectionTestCase.connectWithParam` facade method. | Emits Rails' native `connect params:` call from a typed `ConnectionParam<T>` token. |
| `@:railsActionCableTestConnectionValue` | Internal `ConnectionTestCase.connectionValue` facade method. | Reads a typed identifier from Rails' native test connection. |
| `@:railsActionCableTestStubConnection` | Internal `ChannelTestCase.stubConnection` facade method. | Emits Rails' native `stub_connection identifier: value` for a typed connection identifier. |
| `@:railsActionCableTestReject` | Internal `ConnectionTestCase.assertRejectConnection` facade method. | Emits Rails' native rejected-connection block assertion. |
| `@:railsTestAdapter("rails.minitest" | "rails.rspec")` | `@:railsTest` class; one supported adapter literal. | Selects generated Minitest or RSpec shape; unsupported adapters fail closed. |
| `@:railsTests` | Static declaration-host method inside `@:railsTest`. | Marks the legal Haxe test DSL body that the compiler consumes and erases into Rails-native test cases. |

Detailed domain contracts remain in the corresponding RailsHx design/testing
documents and executable examples. This index owns metadata discoverability and
cross-cutting rules; domain guides own the larger API around each artifact.

## Compiler-Internal Metadata

The following tokens are generated by build macros or used as handoff markers
between typed std facades and compiler passes. Application code must not author
them directly. They are listed so generated sources are explainable and the
documentation coverage gate remains complete.

| Metadata | Owner and purpose |
| --- | --- |
| `@:rubyExternStub` | Extension/Rails build macros mark injected compile-time stubs so the Ruby compiler does not emit fake method bodies. |
| `@:rubyInjectedExtension` | The Ruby extension build macro marks members it injected, preventing duplicate collision diagnostics during repeated macro passes. |
| `@:hotwireContractGenerated` | The Hotwire build macro marks inline accessors generated from `@:hotwireContract` or `@:hotwireHooks` for diagnostics and inspection. Application code authors the public declaration metadata, not this marker. |
| `@:rubyExtensionExpr({...})` | A companion/generator handoff on a static method owned by a type marked with both `@:rubyNoEmit` and `@:rubyAllowRaw`. Schema 1 accepts exactly one literal `template` or constant-string `templateArg`, an optional integer `valueStart`, and indexed placeholders such as `{0}`. The compiler substitutes normally lowered typed arguments and rejects unknown keys, nonconstant templates, missing placeholders, and out-of-range indexes. A value next to an operator, or in front of `.name`, gets the parentheses that Ruby needs there: `{0}.count` with `a || b` is `(a || b).count`. App code should call the typed companion facade, not author this raw carrier directly. |
| `@:railsAssociation` | Model macro handoff carrying the resolved association name for compiler lowering. |
| `@:railsPolymorphicAssociation` | Model macro handoff on the ref of a `@:belongsTo({polymorphic: true})` association, which the compiler rejects in `joins` and `eagerLoad`. |
| `@:railsAttachment` / `@:railsAttachmentKind` | Model macro handoff carrying generated ActiveStorage attachment name/kind. |
| `@:railsClassMacro("method", ["symbols"])` | Companion model macro handoff for a validated Rails class macro. The compiler accepts only a safe Ruby method name and safe symbol literals; companion code remains responsible for domain validation before adding it. On an `extern` model, which has no emitted file, it is warning `RHX2046`. |
| `@:railsField` | HHX/model macro handoff carrying a checked Rails field name derived from typed schema metadata. |
| `@:railsFilter` | Controller lifecycle handoff for already-validated filter declarations. |
| `@:railsFilterMethod("ruby_method!")` | Generated companion field handoff that lets the controller lifecycle DSL consume a safe Ruby filter method without knowing the companion package. |
| `@:railsRequiresFilter("ruby_method!")` / `@:railsRequiresFilterArg(index)` | Generated companion call handoff for the optional `railshx_strict_required_filters` flow check. The direct form carries a safe filter name; the argument form reads a constant string from the checked call. |
| `@:railsTestInclude("Ruby::Module")` | Companion test-helper handoff that requests a validated Ruby module include when the marked helper is used by a generated Rails test. A second argument names the only adapter that needs the module: `"rails.minitest"` or `"rails.rspec"`. |
| `@:railsActionCableParam` | Channel macro handoff for a checked ActionCable param accessor. |
| `@:railsActionCableConnectionParam` | Connection macro handoff for a checked connection param accessor. |
| `@:railsActionCableConnectionAssign` | Connection macro handoff for a typed connection assignment. |
| `@:railsActionCableConnectionAccess` | Channel macro handoff for a typed identifier exposed by the connection. |
| `@:railsSharedParent` | The build macro marks a class without Rails metadata that extends a job, channel, or mailer. It is written as a Rails class, and it needs no `perform` or `subscribed`. |
| `@:railsNoEmit` | Legacy/internal Rails erasure marker; new cross-layer compile-time-only types use `@:rubyNoEmit`. |
| `@:rails_hxx_inline_markup` / `@:rails_hxx_no_inline_markup` | Rails inline-markup parser sentinels that prevent duplicate HHX rewriting; never an app-facing API. |

## Metadata Review Checklist

Before adding a new compiler metadata contract:

1. Define a reusable compiler concept rather than a package-name special case.
2. Specify valid placement, literal/type arguments, generated artifact shape,
   interactions, and failure diagnostics in this reference.
3. Add positive generated snapshots and negative compile coverage.
4. Keep unsafe authority narrow and document how it is prevented from leaking
   into app APIs.
5. Add the metadata token to the appropriate public or internal section before
   `test:compiler-metadata-docs` can pass.
