# RailsHx Escape Hatch And Security Audit

This audit names every production-relevant unsafe boundary currently allowed by
RailsHx and records how it is controlled. The goal is not to ban all Ruby/Rails
escape hatches; the goal is to make them explicit, searchable, opt-in, and
replaceable with typed APIs over time.

Tracking gate: `haxe.ruby-bjv.4` (closed).

## Policy

- Default app-facing RailsHx code should use typed APIs, generated refs, macros,
  HHX, typed externs, and Rails-native generated output.
- Escape hatches must be named like escape hatches: `raw`, `external`,
  `existing`, `unchecked`, or a similarly explicit term.
- Checked escapes are preferred over unchecked escapes. For example,
  `Template.existing("legacy/badge") : Template<TLocals>` checks filesystem
  presence, while `Template.external("legacy/badge")` is lower-level.
- File-backed macros and generators fail closed by default. Missing templates,
  RBS files, Ruby source files, route dumps, or extension sources are errors
  unless the API name explicitly says the source is external/unchecked.
- LLM assistance is advisory only. It may suggest typed contracts, but cannot
  bypass generator validation, Haxe compilation, Ruby syntax checks, Rails
  runtime gates, or human review.
- Canonical RailsHx examples, especially `examples/todoapp_rails`, must avoid
  raw Ruby, raw ERB, unchecked paths, and casual `Dynamic` when a typed RailsHx
  API exists.

## Hardening Beads

Every bead in this table is closed. Each one put a control in the inventory
below in place.

| Bead | Priority | Scope | Required outcome |
| --- | --- | --- | --- |
| `haxe.ruby-bjv.4.1` | P1 | SQL/string escapes | Enforce the SQL/string policy across ActiveRecord, migrations, templates, Turbo, and related Rails APIs. |
| `haxe.ruby-bjv.4.2` | P1 | `Dynamic` boundaries | Classify and replace app-facing `Dynamic` uses with typed facades, abstracts, or generated contracts where possible. |
| `haxe.ruby-bjv.4.3` | P1 | Template/path escapes | Harden `Template.named`, `Template.external`, `@:railsTemplate(...)` paths, and filesystem checks. |
| `haxe.ruby-bjv.4.4` | P1 | Generator/LLM inference | Keep adoption inference deterministic, fail-closed, reviewable, and non-executing. |
| `haxe_ruby-fj0j.5` | P1 | Unescaped HTML sinks | Reject non-literal values at script, URL, and unsanitized-HTML sinks in HHX unless an explicit trust abstract is used. |
| `haxe_ruby-fj0j.19` | P2 | Remaining HHX sinks | Reject non-literal values at `style`, `srcdoc`, `srcset`, script sources, and asset-helper sources unless the matching typed safe value is used. |
| `haxe_ruby-08b2` | P1 | Generator output containment | Reject manifest-owned, forced, manifest-file, route-extern, and parent-directory symlink escapes before any write or clean mutation. |
| `haxe_ruby-fj0j.41` | P1 | Methods Rails runs by name | Emit the private Haxe instance methods of controllers, mailers, mailer previews, and channels as private Ruby methods, and reject a private method as a typed route target or lifecycle `only`/`except` action. |
| `haxe_ruby-fj0j.42` | P3 | Channel lifecycle callbacks | Emit a channel's `subscribed` and `unsubscribed` as private Ruby methods whatever their Haxe visibility, so a client cannot `perform` them. |
| `haxe_ruby-fj0j.43` | P1 | Instance variables of Rails artifacts | Declare the accessors of the private Haxe instance variables of controllers, mailers, and channels below the Ruby `private` line, so Rails does not run them as actions and a client cannot `perform` a channel setter. |

## Escape Hatch Inventory

The Follow-up column names the beads that delivered or own each control. Every
bead it names is closed. Open work on these boundaries is tracked under the
emitted-artifact safety epic `haxe_ruby-fj0j`: ERB neutralization inside script
and style text (`haxe_ruby-fj0j.14`, `haxe_ruby-fj0j.22`), HHX URL and source
sinks (the SVG animation, form target, and root glob limits below), output
containment and the ownership manifest (`haxe_ruby-fj0j.17`,
`haxe_ruby-fj0j.23`, `haxe_ruby-fj0j.24`, `haxe_ruby-fj0j.25`), an opt-in strict
mode against `Dynamic` and `cast` in app code (`haxe_ruby-fj0j.31`), and the
remaining `Dynamic` in model criteria (`haxe_ruby-fj0j.40`). The canonical
client and Turbo facade cleanup is `haxe_ruby-xq5l.8`.

| Boundary | Default | Escape hatch | Current enforcement | Tests/docs | Follow-up |
| --- | --- | --- | --- | --- | --- |
| Raw Ruby injection | Typed std/runtime wrappers, externs, macros, or generated RailsHx APIs. | `untyped __ruby__(...)` inside narrowly scoped `@:rubyAllowRaw` modules/types. | `reflaxe_ruby_strict_examples` rejects raw injection in examples/tests; `reflaxe_ruby_strict` rejects project-source raw injection; raw call first argument must be a constant string. | `npm run test:strict-boundaries`; README strict policy; AGENTS rule forbids app-level raw Ruby. | Keep as-is for std/runtime internals; use `haxe.ruby-bjv.4.2` for app-facing dynamic/raw replacements. |
| Compiler-erased companion Ruby expressions | Typed companion macros validate domain metadata and expose ordinary typed Haxe calls; generated app contracts stay free of raw authority. | Internal `@:rubyExtensionExpr` carriers on a type marked with both `@:rubyNoEmit` and `@:rubyAllowRaw`. | Schema 1 accepts only a literal template or constant-string template argument, validates keys/indexes/placeholders, and substitutes values through normal typed Ruby/HHX lowering. Core contains no companion package/schema/helper/tag coupling; `test:devisehx-core` guards that boundary without banning ordinary Rails `devise_for`, and a non-Devise compile fixture proves the carrier is reusable. | `npm run test:devisehx-core`; `npm run test:devisehx-controller`; `docs/compiler-metadata.md`. | Owned by `haxe_ruby-8q9`; do not add a registry or runtime plugin path without a concrete second lifecycle requirement. |
| Nested attributes that Ruby code accepts | `@:acceptsNestedAttributes({...})` on the association: RailsHx writes the Rails line and checks each permit list, form and test against it. | `@:acceptsNestedAttributes({external: true})` for an association that an initializer or another Ruby file configures. | The option only stops warning `RHX2056` and types the rows of `create` and `update`. It emits no Ruby, no raw text and no permit entry, and it cannot stand with another option. A request still needs a permit list that names each attribute. | `npm run test:negative -- rails_models/nested_attributes rails_params/json_rows_without_keys`; `docs/railshx-query-guide.md`. | None. Rails raises for an attribute that no Ruby code accepts. |
| Raw ERB authoring | HHX through `@:railsTemplateAst(...)`, typed `HtmlNode`, typed locals, and compiler-emitted ERB. | `@:railsAllowRawErb` on `@:railsTemplate(...)` classes. | Compiler rejects raw ERB bodies unless the explicit metadata is present. Canonical todoapp smoke rejects `@:railsAllowRawErb` in todoapp source. | `npm run test:negative -- rails_views`; `npm run test:todoapp-rails`; AGENTS hard rule for HHX default. | `haxe.ruby-bjv.4.3`, `haxe.ruby-bjv.3.4` for broader HHX helper coverage. |
| Script text in HHX | String literals in `<script>`/`<style>` bodies, `<javascript_tag content="...">`, and inline `on*` handlers; data passed through `data-*` attributes. | `TrustedScript.unchecked(value)` for non-literal `javascript_tag` content and `on*` handlers. `<script>` and `<style>` bodies have no escape hatch. | `RailsTemplateSinkPolicy` rejects `${...}` and helper tags inside `<script>`/`<style>`, and rejects any `javascript_tag` content or `on*` value that is neither a compile-time string nor a `TrustedScript`. `TrustedScript` has no implicit conversion from `String`. `<highlight sanitize=${false}>` is accepted only for a literal text. | `npm run test:rails-literal-escaping` (negative fixtures and the `_allowed_sinks` snapshot); `docs/railshx-typed-views.md`. | `haxe_ruby-fj0j.5`. |
| URL sinks in HHX | String literals, Rails route helpers (`*_path`/`*_url` externs and companion route carriers), literal-prefixed paths such as `"/todos/" + id` whose literal also fixes the origin, non-string values such as models, and `SafeUrl.checked(value)`, which renders `"#"` unless the value is `http:`, `https:`, `mailto:`, `tel:`, an absolute path, a fragment, or a query. | `SafeUrl.unchecked(value)` for a reviewed URL that the compiler cannot prove, including a deliberate `javascript:` literal. | `RailsSvgAnimationPolicy` finds the SVG animations that write `href`; a script URL there runs when a person clicks the link (seen in Chromium 151). `RailsTemplateSinkPolicy` checks `href`, `xlink:href`, `src`, `action`, `formaction`, `poster`, `data`, `cite`, `background`, `manifest`, and `ping` attributes plus the URL of `<link_to>`, `<button_to>`, and `<form_with>`. Literal `javascript:`/`vbscript:` URLs and character references in the scheme position fail; an arbitrary `String` expression fails. A prefix that a `String` value can turn into `//host` also fails: a lone `"/"` before the value, a `"//host"` literal that does not end its host, and a route helper that can return `/` joined to the value with nothing or only `"/"` between them. `RailsTemplateUrlShape` reads the URL; it knows the path of a route helper from `@:railsRoutePath`. A host that the value can continue (`"https://example.com" + value`), a second slash after a root helper (`rootPath() + "/notes/"`), and a `<meta http-equiv="refresh">` target from a `String` have the warning `RHX2041`, an error with `-D reflaxe_ruby_strict_url_origins`. `SafeUrl` has no implicit conversion from `String`. | `npm run test:rails-literal-escaping` (negative fixtures, snapshot, a Ruby render of the allow-list, and the rendered URLs resolved by a browser-standard URL parser); `npm run test:negative -- rails_views` for SVG animations; `docs/railshx-typed-views.md`. | `haxe_ruby-fj0j.5`, `haxe_ruby-fj0j.27`, `haxe_ruby-fj0j.29`, `haxe_ruby-fj0j.30`, `haxe_ruby-fj0j.48`. |
| URLs that load page content in HHX | The URL-sink forms that fix the host: a literal, a route helper, and a literal prefix with a path or a complete host. | `SafeUrl.unchecked(value)`, or `SafeUrl.unchecked(SafeUrl.checked(value))` to keep the scheme check. | `RailsTemplateSinkPolicy` rejects `SafeUrl.checked(...)` at a stylesheet `<link>`, `<base>`, `<turbo_frame>`, and `<turbo-stream-source>`, because it accepts every host. At `<iframe>`, `<frame>`, `<object>`, and `<embed>` it is the warning `RHX2041` in major 1: the document there cannot change the page. A `SafeUrl` whose source the compiler cannot see has the warning `RHX2041`. | `npm run test:rails-literal-escaping` (one negative compile for each sink, and a render of the accepted forms). | `haxe_ruby-fj0j.28`. |
| Script sources in HHX | A string literal in `<script src=...>`, SVG `<script href=...>`, and `<javascript_include_tag src=...>`. | `TrustedScript.unchecked(value)` for a reviewed source. `SafeUrl` is not accepted: a scheme check does not make a user-chosen script file safe. | `RailsTemplateSinkPolicy` rejects every other value at a `<script>` `src`, `href`, or `xlink:href` attribute, at a `src` attribute of `<javascript_include_tag>`, and at the `javascript_include_tag` source. | `npm run test:rails-literal-escaping` (negative fixtures, snapshot, and a Ruby render of the helper arguments). | `haxe_ruby-fj0j.19`. |
| Media and feed helper sources in HHX | The URL-sink forms (literal, route helper, literal-prefixed path, non-string value, `SafeUrl.checked(value)`) for `<image_tag>`, `<picture_tag>`, `<audio_tag>`, `<video_tag>`, `<favicon_link_tag>`, `<preload_link_tag>`, and the `<auto_discovery_link_tag>` URL. | `SafeUrl.unchecked(value)`. | `RailsTemplateSinkPolicy` applies the URL rule to each helper source, including the rule that a literal prefix must fix the origin. `<stylesheet_link_tag>` already takes a literal name only. | `npm run test:rails-literal-escaping` (negative fixtures, snapshot, and a Ruby render of the helper arguments). | `haxe_ruby-fj0j.19`. |
| `style` attributes in HHX | A string literal, or `SafeCss.declarations({property: value})`: property names are checked at compile time and each value is filtered at render time. | `SafeCss.unchecked(value)` for reviewed CSS text. | `RailsTemplateSinkPolicy` rejects every `style` value that is neither a compile-time string nor a `SafeCss`, on elements and on helper tags. `SafeCss` has no implicit conversion from `String`. | `npm run test:rails-literal-escaping` (negative fixtures, snapshot, and a Ruby render of the value filter with hostile values). | `haxe_ruby-fj0j.19`. |
| `srcdoc` attributes in HHX | A string literal. | None. Load the document with `src` from a Rails route. | `RailsTemplateSinkPolicy` rejects every non-literal `srcdoc`. `SafeHtml`, the type of an `_html` text, is refused in every attribute (`RHX2066`), so no escape hatch exists. | `npm run test:rails-literal-escaping` (negative fixture and snapshot). | `haxe_ruby-fj0j.19`. |
| Translated HTML | `Texts.*` methods for the keys of the YAML files. An `_html` text is `SafeHtml`, and Rails escapes each of its values; every other text is a `String`, which a view escapes. | None for markup: no API makes `SafeHtml` from a `String`. | Outside views, controllers and mailers the compiler emits `ActionController::Base.helpers.t`, because plain `I18n.t` does not escape. The YAML files themselves are trusted markup, as in Rails. | `npm run test:translations` renders `<script>` in plain, `_html` and plural `_html` texts; `npm run test:negative -- rails_translations`. | `haxe_ruby-5ef1.1`. |
| Translation keys and names from data | Generated methods, `Locales.de`, and `Texts.date.formats.short`. | `I18n.lookup(group, key, fallback)` for one key of a checked group, `Locale.named(name)`, `LocalizeFormat.named(name)`. | `lookup` accepts only a named group of plain texts, needs a fallback, and always emits `I18n.t` with a `scope`, so the result is a `String` that a view escapes. A key with a dot can reach a text below the group, but not outside it. `I18n.availableLocale(name)` is the checked form for a locale from a request; an unknown `Locale.named` raises in Rails. | `npm run test:translations`; [Translations Guide](railshx-translations-guide.md). | `haxe_ruby-5ef1.1`. |
| Cached values and cache keys | `CacheKey.named("...")` with a declared value type; `KeyPart` takes a model, a relation, a text, a number, a locale, or a list. | None. | `CacheKey` refuses `Dynamic`, functions, models, and class instances (`RHX2069`). The carriers of `KeyPart`, `TextValue` and `HtmlValue` are `Dynamic` inside the abstract, because Ruby takes values without a common type; nothing can be read from them. | `npm run test:rails-cache`; `npm run test:negative -- rails_cache`. | `haxe_ruby-5ef1.2`. |
| `srcset` and `imagesrcset` attributes in HHX | A string literal with no `javascript:`/`vbscript:` candidate, or `SafeSrcset.candidates([{url: ..., descriptor: "2x"}])`, where each URL is a literal or a `SafeUrl` and each descriptor is a literal. | `SafeSrcset.unchecked(value)` for a reviewed list. | `RailsTemplateSinkPolicy` rejects every other value. `SafeSrcset.candidates` percent-encodes whitespace and commas in each non-literal URL at render time, so one URL cannot add a candidate. `SafeSrcset` has no implicit conversion from `String`. | `npm run test:rails-literal-escaping` (negative fixtures, snapshot, and a Ruby render of the encoding). | `haxe_ruby-fj0j.19`. |
| Existing Rails ERB | Haxe-owned templates use `Template.of(...)`/`Template.layout(...)`; external Rails-owned ERB uses checked contracts. | `Template.existing("path") : Template<TLocals>` / `Component.existing("path", "slot")` for checked Rails-owned ERB; `Template.external("path")` when a synthetic/test fixture cannot be discovered. | `Template.existing`, `Component.existing`, and `StreamTarget.existing` require string literals, reject absolute/traversal/empty/backslash paths, and check `app/views`/`rails/app/views` through one resolver (`rails.macros.RailsViewRoots`). It searches only the project: the directories from the source file up to the compiler working directory, the working directory, and the `ruby_output` Rails app. A file found only in a parent above the working directory (which earlier releases accepted silently, up to the top-level directory) is warning `RHX2015`, an error with `-D reflaxe_ruby_strict_view_roots`; parents that the earlier walk never reached are not searched. Each matching file is a compile-server dependency of the referencing module, so a deleted or edited ERB file fails the next warm compile. Component slots must be safe Haxe/Ruby local identifiers. `Template.external` remains typed for locals but does not check filesystem presence. | `npm run test:rails-view-roots`; `npm run test:warm-server-parity`; `npm run test:rails-interop`; `npm run test:components`; `npm run test:hotwire-contract`; `npm run test:rails-adopt-generator`; gradual adoption docs. | `haxe.ruby-bjv.4.3` for more complete path/unchecked policy; `haxe_ruby-fj0j.9`. |
| Rails template/layout path strings | Typed template refs: `Template.of(ViewClass)`, `Template.layout(LayoutViewClass)`, and checked `Layout.named("application")` for explicit lower-level layout literals. | `@:railsTemplate("...")`, `Template.named("...")`, and `Template.external("...")`. | Literal-only and path-shape checks exist for compiler-owned paths; absolute, traversal, empty, repeated-slash, and backslash paths fail; missing Haxe-owned view classes fail through typed refs; raw layout strings are rejected by `ViewMacro.renderTemplateWithLayout`. | `npm run test:negative -- rails_views`; type-safety review. | `haxe.ruby-bjv.4.3`. |
| Controller rescue constants | Typed exception externs such as `rails.active_record.RecordNotFound` with `rescueFrom(RecordNotFound, handler)`. | `rescueFromNamed("Ruby::Constant", handler)` for Ruby exceptions that do not have a typed extern yet. | The named form requires a safe Ruby constant path and still validates the handler method through the controller lifecycle DSL. | `npm run test:action-controller-params`; controller guide. | `haxe.ruby-bjv.3.3`, `haxe.ruby-bjv.4.1` for broader controller/string policy coverage. |
| Methods Rails runs by name | Public Haxe instance methods are the actions. A private Haxe instance method of a `@:railsController`, `@:railsMailer`, `@:railsMailerPreview`, or `@:railsChannel` class is emitted below a Ruby `private` line, so it is not in Rails' `action_methods` (routes, dynamic `:action` segments, `Mailer.name(...)`), ActionCable's `action_methods` (client `perform`), or `ActionMailer::Preview.emails`. Rails still calls it as a filter, a `rescue_from` handler, a `helper_method` helper, or an ActionCable lifecycle callback. A channel's `subscribed` and `unsubscribed` are private Ruby methods also when they are public in Haxe. | None. A method that clients or routes may call is declared `public`; a Rails-owned route, a dynamic `:action` segment, or `externalTo("controller#action")` can reach only public methods. | `RailsActionVisibility` emits the `private` section and lowers a Haxe call of a private method on another receiver (a static method, a public property with a private getter, `@:privateAccess`) to `__send__`. `RoutesDsl` rejects a private route target and `ControllerDsl` a private `only`/`except` action (`RHX2024`). Earlier releases emitted every method as public: a helper such as `requireAdmin` was an action that skipped the filters `only:` scoped to the real actions, and a subscriber could `perform` any channel helper. Not affected: jobs (ActiveJob calls only `perform`) and cable connections (ActionCable calls `connect` and `disconnect` only when `respond_to?` is true, which a private method fails). A public `subscribed`/`unsubscribed` was an action in earlier releases, as in a channel from the Rails generator: a subscriber could perform `unsubscribed` to stop its streams while it stayed subscribed, or `subscribed` to run the subscription code again. ActionCable calls both without a receiver, so `RailsActionVisibility` now emits them private (the Ruby name decides) and lowers a Haxe call of them on another channel object to `__send__`; `receive` stays an action. | `npm run test:action-controller-params` (private filters, a Rails-owned route to a private helper answers 404, `__send__` receivers); `npm run test:action-cable` (a `perform` of the private helper transmits nothing; a `perform` of `subscribed` or `unsubscribed` runs nothing, the callbacks still run for Rails, and the `__send__` call reaches `subscribed`); `npm run test:action-mailer` (action and preview lists); `npm run test:routes-dsl` (negative compile); the todoapp `controller_actions_test.rb`; the `rails_private_actions` and `rails_channel_callbacks` snapshots; controller, ActionCable, and ActionMailer guides. | `haxe_ruby-fj0j.41`, `haxe_ruby-fj0j.42`. |
| Instance variables of Rails artifacts | Instance variables without `public`. The compiler declares each one with `attr_accessor`, and for a `@:railsController`, `@:railsMailer`, or `@:railsChannel` class it puts the accessor of a private Haxe variable below the Ruby `private` line. A public variable whose write access is `null`, `never`, `set`, or `ctor` gets a public `attr_reader` and a private `attr_writer`. Code of the class reads and writes the variable on `self` (`self.count`, `self.count = 1`), which Ruby allows for a private accessor; views and mail templates still read `@count`. | A `public var` with public reads and writes keeps its public `attr_accessor` (1.x: the user declared it public). For a controller, mailer, or channel its writer is an action, so the compiler warns (`RHX2033`); `-D reflaxe_ruby_strict_public_artifact_variables` makes the warning an error. | `RailsActionVisibility.memberLines` emits the accessors in the `private` section and `RailsActionVisibility.reachVariable` lowers a Haxe access on another receiver (`other.count` in the class, a static method, `@:privateAccess`) to `receiver.__send__(:count)` and `receiver.__send__(:count=, value)`. Earlier releases declared every accessor public: ActionCable listed `count` and `count=` as actions, and a client `perform("count=", ...)` replaced the channel state with the client's data Hash (reproduced with Rails 8.1.4.1: the next action raised `NoMethodError`); `action_methods` of a controller listed `heading` and `heading=`, and a route that named the reader ran it (Rails answered 406 instead of 404); ActionMailer listed `product_name` and `product_name=` as mail actions. Not a security boundary: `@:railsJob` and `@:railsCableConnection` classes have no Rails dispatch by name, so by default they keep the public accessors of earlier releases, which Ruby callers may use (1.x); the opt-in `-D reflaxe_ruby_private_members` declares them below `private` as well. | `npm run test:action-cable` (a `perform` of `count=`, `count`, or `total=` runs nothing and leaves the state unchanged; the fixture connection's `connect` sets and reads its variable, with public accessors by default); `npm run test:action-controller-params` (`action_methods` is `["index"]`, a route to the reader answers 404, the filter-set variable reaches the action); `npm run test:action-mailer` (the mail actions are `["receipt"]`, the mail action reads the variable); `npm run test:active-job` (the default keeps public accessors and `perform` works; under the opt-in define the accessors are private); `npm run test:action-cable` also runs the connection both ways; the `__send__` access in each lane; the `RHX2033` warning and strict error in the controller, mailer, and channel lanes; the `rails_private_state` and `rails_private_state_private_members` snapshots; controller, ActionCable, and ActionMailer guides. | `haxe_ruby-fj0j.43`. |
| Haxe-owned Rails routes | Typed route declarations such as `to(Controller, action)`, `externalTo("legacy/posts#show")`, checked route names, checked path literals, and `mountExternal(rubyConst("Sidekiq::Web"), at("/sidekiq"))`. | `uncheckedRubyRoute("...")` for a raw Rails route line that RailsHx cannot model yet. | The raw form requires `-D railshx_allow_unchecked_routes`, requires a single-line literal, and is covered by route DSL negative/positive smoke tests. It must stay out of canonical examples; future route manifest/parity work must mark raw entries opaque and compare Rails output where possible. | `npm run test:routes-dsl`; routing design doc; AGENTS routing rule. | `haxe.ruby-2pd.5`, `haxe.ruby-bjv.4.1`. |
| SQL/string-bearing query APIs | Typed refs/builders such as `Todo.f.title`, criteria objects, `Expr`, `Aggregate`, `Order.many`, `Projection.pluck`, `Projection.group`, `Group.count`, and `Group.countHaving`. | `whereSql(Sql.unsafeWhere(...))`, `whereNotSql(...)`, `orderSql(Sql.unsafeOrder(...))`, and `reorderSql(...)` for raw fragments RailsHx cannot model yet. | The unsafe constructor names and relation method names are searchable; plain `.where("...")` / `.order("...")` / grouped aggregate strings remain rejected in canonical sources; SQL fragments stay model/kind typed through `Sql<TModel, TKind>`. | `docs/railshx-sql-string-policy.md`; `docs/railshx-query-guide.md`; `npm run test:sql-string-policy`; `npm run test:negative -- rails_queries`; `npm run test:active-record-model`. | `haxe.ruby-bjv.4.1`, `haxe.ruby-bjv.10`. |
| ActiveRecord custom lock strings | Typed lock helpers such as `Lock.forUpdate()`, `Lock.share()`, and `Lock.noWait()`. | `Lock.custom("...")` for database-specific lock strengths that Rails accepts but RailsHx does not model yet. | The API name is explicit, and normal examples prefer typed lock helpers. Future custom-lock use in canonical samples should document why a typed helper is insufficient. | `docs/railshx-query-guide.md`; `examples/active_record_model/README.md`; `npm run test:active-record-model`. | `haxe.ruby-bjv.4.1`, `haxe.ruby-bjv.3.1`. |
| Migration unknown tables | `models`/`knownModels` registry validates tables, columns, indexes, and foreign keys. | `externalTables: ["legacy_events"]` for Rails-owned schema outside Haxe metadata. | Unknown known-model tables/columns fail closed; external table names must be safe Rails table identifiers and intentionally skip column validation. A migration without `models`/`knownModels` stays unchecked, except that a table name one edit away from a model table, a migration-created table, or an `externalTables` entry is warning `RHX2013` (error with `-D reflaxe_ruby_strict_migration_tables`). | `npm run test:negative -- rails_migrations`; migration comments in todoapp README. | `haxe.ruby-bjv.4.1`, `haxe.ruby-bjv.3.2`. |
| Migration SQL statements | The other `MigrationOperation` values, `Backfill`, and the closed `SqlDefault` set. | `ExecuteSql(up, down)` and `DataMigration(up, down)`. They have the same checks and the same Ruby; the name tells the reviewer whether the schema or the rows change. | Both arguments must be string literals that are not empty (`RHX2004`), so no value from a request, the environment, or a variable can enter the SQL, and each statement has a rollback. The Ruby string escapes `#{...}`. RailsHx does not parse the SQL: the author owns its meaning, its database, and whether `down` really undoes `up`. No example uses either operation. | `npm run test:negative -- rails_migrations/sql_without_rollback`; the `rails_migration_operations` snapshot; `npm run test:sql-string-policy`. | `haxe_ruby-zsf.10`. |
| Migration constraint expressions | The other options are identifiers or typed values that the compiler checks. | The SQL expression of `AddCheckConstraint`, `AddExclusionConstraint`, `AddExclusionConstraintIfNotExists`, `RemoveExclusionConstraint`, and `RemoveExclusionConstraintIfExists`, of a `checkConstraints` or `exclusionConstraints` entry in `ChangeTable`, and the `where` of an exclusion constraint. | Each one must be a string literal that is not empty, and the Ruby string escapes `#{...}`. The compiler does not parse the expression or check the columns in it; the database does this when the migration runs. | `npm run test:negative -- rails_migrations/check_constraint_not_literal` and `exclusion_where_not_literal`; the `rails_migration_operations` snapshot; `npm run test:sql-string-policy`. | `haxe_ruby-zsf.10`. |
| Migration data backfill | `Backfill(table, column, [TextPart("..."), ColumnPart("...")], {})`: fixed text and columns of the same row. | `DataMigration(up, down)` with two SQL literals, for a value that the database must calculate. | `Backfill` has no SQL text. The compiler checks the names against the known schema and escapes the text for a Ruby string, so `#{...}` in it stays text; Rails quotes the values. The migration uses its own class, not the app model. | `RailsMigrationBackfill`; `npm run test:rails-model-contracts` runs it on SQLite with quotes and `#{...}` in the rows. | `haxe_ruby-5ef1.25`. |
| Migration column defaults | `defaultValue` literals, `StringDefault`, `IntDefault`, `FloatDefault`, `BoolDefault`, `JsonDefault("{}")` with JSON text that the compiler parses, and the closed set `CurrentTimestamp`/`CurrentDate` in `defaultSql` and `SqlDefault`. | None for a default. `ExecuteSql(up, down)` is the general SQL form, with two literals. | No text of the author reaches SQL without quotes: each `MigrationSqlDefault` value is one fixed text in `RailsMigrationDefaults`, and Rails quotes every other default. A default that does not fit the known column type is reported (`RHX2036`, `RHX2042`); for `StringDefault` in `ChangeDefault` it is a warning, an error with `-D reflaxe_ruby_strict_migration_defaults`. | `npm run test:negative -- rails_migrations`, and the `rails_migration_operations` snapshot; `npm run test:migration-databases` (real SQLite, and PostgreSQL and MySQL when given). | `haxe_ruby-w7fn.4`. |
| Generator/adoption source files | Deterministic metadata from Rails source, RBS, YARD, routes, schemas, Bundler, or typed Haxe metadata. | Suggest-only discovery, review-marked source-shape skeletons, a no-write closed-grammar migration dry-run, a digest-bound migration ownership transfer with journal recovery, and future LLM-assisted patches. | Missing explicit source/RBS/YARD files fail closed; explicit RBS is canonicalized inside the canonical app root, rejects symlink escapes and malformed structure, and emits only precise-or-omitted methods without broad fallback types; source-backed adoption parses without executing app or gem code; migration dry-run accepts one validated top-level file, compiles only generated Haxe in a disposable root, reparses generated Ruby, and never writes or executes source; the migration ownership transfer writes only with the candidate, source, Haxe, and generated-Ruby digests of a reviewed dry-run, derives each again and stops before any write on a mismatch, an owned source, or an occupied destination, rehashes every input after its journal, commits the Haxe source, generated migration, and manifest through a synced undo journal outside `db/migrate`, refuses `--force`, and leaves only the before-state or after-state after `--recover`; while a transfer is unfinished, compiles, generator writes, and `hxruby:clean` stop; after a transfer, a compile that would change the transferred migration's recorded bytes, replace a hand edit, or no longer emit it stops before any write (`RHX2025`), and `hxruby:clean` keeps the migration; the rewrite review of a transferred migration writes nothing, reads the recorded bytes only when they still have the manifest digest, and prints the rewrite define only when the closed parser reads the same operations from the new Ruby; generic gem adoption resolves its root through Bundler, canonicalizes `lib` sources, rejects symlink escapes, and makes any YARD-backed constant precise-or-omitted across reopenings; packages, Ruby constants, locals, Haxe type strings, and template paths are validated before Haxe source is emitted; generators protect existing wrappers. | `npm run test:rails-adopt-generator`; `npm run test:migration-parser`; `npm run test:migration-adoption-dry-run`; `npm run test:migration-ownership-transfer` (crash at each transfer step, then recovery; the compiler drift stop after a real transfer); `npm run test:migration-rewrite-review`; `npm run test:yard-adopt-generator`; gradual adoption, migration authority, gem-layer, and Ruby extension docs. | `haxe.ruby-bjv.4.4`, `haxe_ruby-zsf.6`, `haxe_ruby-zsf.8`, `haxe.ruby-bjv.6`, `haxe_ruby-w7fn.2`, `haxe_ruby-w7fn.3`. |
| Generator output paths | App-relative regular files canonically contained by the declared output root. | `--force` may take over a colliding regular file, but is not a path-containment escape. | The shared writer canonicalizes existing ancestors, rejects symlink output leaves, uses no-follow writes, protects the ownership manifest, and validates every cleanup path before deletion. The route extern atomic writer uses the same boundary. | `npm run test:generator-common`; generated artifact ownership docs. | `haxe_ruby-08b2`. |
| Compiler output paths | Every file a compile writes passes one ownership check before the first write. An existing file is replaced only when the previous `.railshx/manifest.json`, a RailsHx generated header (Ruby or ERB), or Reflaxe's previous `_GeneratedFiles.json` proves RailsHx ownership. The compiler reads the manifest with the rules of the Ruby generator reader (`RailsOwnershipManifest`: JSON object, version 1, an array of entries with a safe relative `output`, no repeated output, and a lowercase SHA-256); any other manifest stops the compile. `test/rails_output_ownership/manifest_contract.json` holds the shared cases that both readers run. Pure Ruby output has no manifest: a generated header or the known text of a copied runtime file proves ownership, a file that is certainly not compiler output stops the compile (`RHX2038`), and an uncertain one is replaced with a deprecation warning. A listed stale `.rb` file without a header is kept, not deleted (`RHX2040`). | `-D railshx_force_output_ownership` replaces existing Rails-owned files at emitted paths and records them as RailsHx-owned; it also replaces hand-written files at emitted paths of pure Ruby output. `-D reflaxe_ruby_strict_output_ownership` makes the uncertain pure Ruby cases an error. For a Rails-owned file under `db/migrate/` this is deprecated: the file is still replaced, as in earlier 1.x releases, with `RHX2020` as a warning that names the digest-bound migration ownership transfer; `-D reflaxe_ruby_strict_migration_ownership` makes it the `RHX2020` error. `-D railshx_rewrite_transferred_migration=<sha256>` lets a compile change a migration that a reviewed transfer moved to RailsHx, but only to generated Ruby with exactly a listed digest, which the manifest then records. | `reflaxe.ruby.rails.RailsOutputOwnership` checks the complete write plan (class files, ERB, migrations, tests, routes, initializers, runtime files), reports each refused path at its Haxe source, and stops before any write. A type at the path of a file that the compiler writes itself, or two artifacts with one path, stop the compile (`RHX2039`). The force define prints one warning per file it takes over and must not be kept in build files. While `.railshx/migration-transfer/` exists, every compile stops before its first write (`RHX2021`). A transferred migration is written only with its recorded bytes: different generated Ruby, a hand-edited file, or a build that no longer emits it stops the compile (`RHX2025`), and the force define does not bypass this. The rewrite define refuses a value that is not a list of SHA-256 digests and warns for each migration it rewrites and for each digest that no migration needs. The define itself proves nothing about the new bytes: `hxruby:adopt --migrations --review-rewrite` is the check to run first. It refuses a migration that is not transferred, a file that no longer has the recorded digest, and an unfinished transfer; compiles the current Haxe source in a disposable root; compares the normalized operations of the recorded and the new Ruby with the closed migration parser; runs both on disposable SQLite databases when the application bundle loads Rails and the sqlite3 gem (frozen bundle, development environment, no `DATABASE_URL`), and reports a skip otherwise; prints the define only when the operations are equal; exits non-zero with the operation difference otherwise; and writes no application file. When only the generated Ruby changed, the `RHX2025` error names this command. Before the ownership check, the same module rejects every written or deleted path (emitted files, the manifest, `_GeneratedFiles.json`, stale files) that is absolute, contains `..`, or has a symbolic link at the file or at a parent directory below the output root; the force define does not bypass this, and pure Ruby output gets the same check. The output root itself may be a link. The check is a preflight: Reflaxe's later writes follow links, so a link created between check and write is not covered. | `npm run test:rails-output-ownership`; `npm run test:generator-common`; `npm run test:migration-ownership-transfer` (db/migrate force deprecation warning and strict error, unfinished transfer, transferred-migration drift stop and digest-bound rewrite); `npm run test:migration-rewrite-review` (equal operations print the define that the compile accepts; changed operations, edited files, and migrations that were not transferred print none; no application write); `npm run test:migration-adoption-parity` (the review with the real SQLite comparison); `npm run test:routes-dsl`; `npm run test:scaffold-cli`; generated artifact ownership docs. | `haxe_ruby-fj0j.4`, `haxe_ruby-fj0j.15`, `haxe_ruby-fj0j.17`, `haxe_ruby-fj0j.44`, `haxe_ruby-fj0j.9`, `haxe_ruby-w7fn.2`, `haxe_ruby-w7fn.3`. |
| DeviseHx companion escapes | Generated `DeviseScope<T>`, typed Devise modules, typed sanitizer field refs, typed route/helper metadata, ordinary HHX Rails helpers, and Rails-owned Devise runtime. | `DeviseModule.unsafeCustom(...)`, `DeviseParams.unsafePermit(...)`, `WardenAccess.unsafeWarden(...)`, and explicit Rails-owned route/ERB/force boundaries for shapes DeviseHx cannot author. | Known Devise modules and required schema columns are compile/generator checked; unsafe sanitizer keys must be literals; Warden access is loudly named; unsupported or dynamic route adoption stays Rails-owned instead of entering a nonexistent raw-route API; canonical todoapp keeps Devise runtime in Rails/Bundler. | `npm run test:devisehx-core`; `npm run test:devisehx-controller`; `npm run test:rails-adopt-generator`; `npm run test:routes-generator`; `npm run test:todoapp-rails`; DeviseHx release lane docs. | `haxe.ruby-bjv.6.4.10`, `haxe.ruby-bjv.4.2`, `haxe.ruby-bjv.4.4`. |
| Turbo Stream response bodies | `TurboStreams.append/prepend/before/after/replace/update/remove/refresh`, which build the `<turbo-stream>` tag from a typed target and a server-rendered partial and return an opaque `TurboStream`; `render({turboStream: ...})` takes one action or an array. | `TurboStream.unchecked(markup)` for hand-written stream markup. Deprecated path: a bare markup `String` in `render({turboStream: ...})`. | `TurboStreamBody` accepts `TurboStream` values and arrays of them; `TurboStream` has no `from String`. Rails sends a string body without escaping it, so both the escape hatch and the deprecated path are raw HTML sinks. Earlier releases typed the actions and the render field as `Dynamic`, which accepted any string silently. In major 1 the bare `String` still converts, with a deprecation warning (`WDeprecated`) that names `TurboStream.unchecked`; `-D reflaxe_ruby_strict_turbo_streams` removes the conversion, and makes the deprecated use of an action as a `String` an error too. Both forms are inline identities: the generated Ruby is the string. Search for `TurboStream.unchecked` and for the warning to audit an app. | `npm run test:turbo-streams` (an action used as a `String`: warning, strict error; a `String` used as an action: error); `npm run test:action-controller-params` (markup in `render`: warning, unchanged Ruby, strict error; the unchecked and `Array<Dynamic>` forms); `docs/railshx-turbo-guide.md`. | `haxe_ruby-fj0j.8`. |
| Controller render locals | `ViewMacro.renderTemplate*` with `Template.of(View)`, which checks the locals against `Template<TLocals>` (`RHX2009`). A local that the view and its layout do not declare is a warning, and an error with `-D reflaxe_ruby_strict_undeclared_locals`. | `RenderLocals.unchecked({...})` for a hand-written `render({template: "path", locals: ...})`. | `RenderOptions.locals` is a `RenderLocals`. A bare object still converts, because earlier releases typed the field as `Dynamic`, but the conversion is deprecated (`WDeprecated` names the typed path) and `-D reflaxe_ruby_strict_render_locals` removes it. Scalars are rejected; Rails would reject them at render time. | `npm run test:action-controller-params` (warning, strict error, scalar rejection, unchanged Ruby); `docs/railshx-controller-guide.md`. | `haxe_ruby-fj0j.8`. |
| `Dynamic` in app-facing APIs | Typed facades, generated externs, abstracts, and typed payload/locals/contracts. Generated route helpers use `RouteParam` so required segments are no longer advertised as `Dynamic`; relation-level ActiveRecord `find` uses typed scalar ID overloads instead of `Dynamic`; controller direct render/redirect status kwargs use `Status` through `RenderOptions`/`RedirectOptions`; request negotiation uses typed `RequestFormat` values for `format()`, `formats()`, and `contentMimeType()`; Turbo app code uses `EventTarget` targets and helpers such as `Turbo.addFetchRequestHeader(...)` and the typed `TurboFetchOptions` and `TurboFetchResponse`; ActionCable client subscriptions require a typed `Consumer` handle and typed `Action<TData>` perform tokens; ActionMailer mail options use typed recipient/layout wrappers and typed attachment helpers; ActiveJob `performNow(...)` preserves the `perform(...)` return type and `performLater(...)` returns a typed job handle; ActiveSupport subscriptions use opaque handles without implicit `Dynamic` construction; ActiveStorage default `attach(...)` uses typed signed-id/blob and `Attachable`/`Attachables` values. Turbo Stream actions return an opaque `TurboStream`; controller `render` options are `RenderJson`, `TurboStreamBody`, `RenderLayout`, `RenderLocals`, and `Status` instead of `Dynamic`; component slots are an opaque `Slot` (a `String` converts only with a deprecation warning, an error with `-D reflaxe_ruby_strict_slots`); nested association criteria keep the declared column types of a model that is still being built (`haxe_ruby-fj0j.8`). The controller session takes typed `SessionKey<T>` keys whose value types survive the JSON cookie serializer (the `String` keys with `Dynamic` values warn, and fail under `-D reflaxe_ruby_strict_session_values`); mailer render locals are a `MailRenderLocals` (hand-written locals warn, and fail under `-D reflaxe_ruby_strict_mail_render_locals`); a `<component>` slot local other than `Slot.content()` warns, and fails under `-D reflaxe_ruby_strict_slots` (`haxe_ruby-fj0j.39`). The model `includes`/`preload`/`joins`/`eagerLoad` stubs take `Association<Self, TTarget>` with a method type parameter, as `Relation` does, and a private column type of an associated model (`private enum abstract Grade`) keeps its type in nested association criteria (`haxe_ruby-fj0j.40`). | `Dynamic` only at real runtime interop boundaries, explicit Haxe escapes such as `attachUnchecked(...)`, `Attachable.unchecked(...)`, `Attachables.unchecked(...)`, `performUnchecked(...)`, `MailAddress.unchecked(...)`, `MailLayout.unchecked(...)`, `AttachmentValue.unchecked(...)`, or `attachments().addUnchecked(...)`, `TurboStream.unchecked(...)`, `RenderLocals.unchecked(...)`, `MailRenderLocals.unchecked(...)`, Rails model/object route params via `RouteParam.model(...)`, Rails-owned ActiveStorage blob metadata, the direct-upload headers without a declared type (`DirectUploadHeaders` is the exact type, and the result with `-D reflaxe_ruby_strict_types`), a `Dynamic` value in `render({json: ...})` (`RenderJson` checks the type of each value and warns about a model with `RHX2070`; `-D reflaxe_ruby_strict_json` makes that an error and also refuses `Dynamic`; nothing comes out), the private value in `JsonBody` (`jsonBody(Type)` gives it to app code only after a check of its type, refuses a type with `Dynamic` in it with `RHX2073`, and never puts the value in the message of a `BadRequest`), the deprecated `String` session keys (`Dynamic` values, warning `WDeprecated`), a model column whose type RailsHx cannot resolve (warning `RHX2016`, an error with `-D reflaxe_ruby_strict_model_column_types`), the criteria of a model that declares no `@:railsColumn` (warning `RHX2017`; `-D reflaxe_ruby_strict_model_criteria` types them as `UndeclaredCriteria`, which accepts nothing), or generated review placeholders. | Some lower-level surfaces still use runtime-owned shapes: `Dynamic` and `extern` values in controller render payloads, ActiveStorage metadata/header hashes, generator-inferred unknown types, and explicit unchecked interop calls. Haxe's explicit `Dynamic` can still bypass ordinary static checks, so canonical APIs must not expose it casually. An app can reject all of them in its own source with `-D reflaxe_ruby_strict_types` (`RHX2048`, [Strict Types For App Code](strict-types.md)), and `@:rubyAllowUntyped("reason")` marks each exception. | Compatibility matrix, controller/Turbo/generator docs, `npm run test:todoapp-rails`, `npm run test:turbo`, `npm run test:routes-generator`, `npm run test:active-record-model`, `npm run test:action-cable`, `npm run test:action-mailer`, `npm run test:active-job`, `npm run test:instrumentation`, `npm run test:active-storage`, `npm run test:turbo-streams`, `npm run test:action-controller-params` (typed session keys, the Rails session round trip, the deprecated `String` keys), `npm run test:components` (the `<component>` slot value warning), `npm run test:action-mailer` (mailer render locals). | `haxe.ruby-bjv.4.2`; `haxe_ruby-fj0j.8`; `haxe_ruby-fj0j.39`; `haxe_ruby-fj0j.40`. |
| Behavior-bearing DOM hooks and CSS strings | Typed constants/abstracts shared by HHX, Haxe JS, and Playwright. | Local styling-only class strings. | Todoapp centralizes IDs/selectors/data attrs/storage keys through `shared.TodoHooks` and exports them to Playwright. | `npm run test:todoapp-rails`; `npm run test:todoapp-playwright`. | `haxe.ruby-bjv.3.4`, `haxe.ruby-bjv.3.6` for broader component/Turbo coverage. |

## Literal Escaping Contract

A Haxe string literal is inert text in every RailsHx artifact. It is not an
escape hatch, so the compiler must never let Ruby, ERB, or HTML interpret it.

- **Ruby string literals.** Every emitter prints Ruby strings through
  `reflaxe.ruby.ast.RubyStringLiteral.quote`. It escapes `\`, `"`, newline,
  carriage return, tab, and the three interpolation prefixes `#{`, `#@`, and
  `#$`. This applies to ERB expressions, migrations (`default:`, `execute`),
  `config/routes.rb`, generated tests, and ordinary Ruby output. Do not add
  another quoting helper.
- **Ruby regex literals.** Ruby interpolates `#{`, `#@`, and `#$` inside
  `/.../` too, and an unescaped `/` ends the literal. Every emitter that prints
  a `/.../` literal (`@:validates` format regexes, `rx(...)` route constraints)
  passes the pattern through `RubyStringLiteral.regexSource`, which puts `\`
  before each such `#` and `/`. `\#` and `\/` match a literal `#` and `/`, so
  the regex keeps its meaning. An `rx(...)` pattern that ends with an unpaired
  backslash is a compile error, because it would escape the closing `/`.
- **Ruby inside ERB tags.** Erubi (Rails) and stdlib ERB end a `<% ... %>` tag at
  the first `%>`, even inside a Ruby string. `@:railsTemplateAst` lowering runs
  inside `RubyStringLiteral.withErbTagSafety`, which prints `%>` as `%\>`. Ruby
  reads that as `%>`, and the template scanner does not.
- **Static HTML attribute values.** These are template text, not Ruby. A constant
  Haxe value (`title=${CONST}`) gets `&`, `"`, `<`, and `>` replaced with
  character references, so it cannot close the attribute or start an ERB tag
  (`<%` becomes `&lt;%`). An attribute written as HHX markup (`alt="Tom &amp;
  Jerry"`) gets the same treatment, but a well-formed character reference keeps
  its `&`. The compiler always writes double quotes, so `'` stays as written.
- **Static HHX text.** Text is markup source and stays as written, except that
  `<%` becomes `&lt;%`. A trailing `<` also becomes `&lt;`, because adjacent
  nodes are printed with no separator: hand-built `Text("<")` followed by
  `Text("%= x %>")` would otherwise make a live ERB tag.
- **Static text in raw-text elements.** A browser does not decode `&lt;` in
  `<script>`, `<style>`, `<xmp>`, `<iframe>`, `<noembed>`, `<noframes>`, and
  `<plaintext>` (in any letter case), so ERB must print the text itself.
  `RailsTemplateLiteralText` writes `<% ... %>` as the ERB literal
  `<%% ... %>`. It writes a `<%` without its own `%>` as `<%= raw("<%") %>`, and
  a trailing `<` as `<%= raw("<") %>`. The two `raw` calls have a fixed argument
  from the compiler. So every `<%` in this text is either a complete ERB literal
  or a fixed tag, and it cannot take a later tag of the view. The rule for values
  did not change: `RailsTemplateSinkPolicy` still rejects each `${...}` and each
  helper tag in `<script>` and `<style>`.
- **Strict-locals text.** Rails 7.1 and later look for `# locals: (...)` in the
  whole template source, not only in `<%# ... %>`, and put the parentheses into
  the Ruby signature of the template. Literal text such as
  ``# locals: (x: `id`)`` would run. `RailsTemplateLiteralText.checked` reports it
  in the finished ERB of a `@:railsTemplateAst` view, in text, attributes, and
  expressions. A raw ERB body is Ruby source, so the check does not apply there.
- **Element and attribute names.** Names are not escaped. A name with
  whitespace, quotes, `<`, `>`, `/`, `=`, or `%` is a compile error. `%` is
  rejected because `<` + name would otherwise open an ERB tag. The check is a
  denylist, so names such as `@click`, `:class`, `x-on:click`, `data-*`, and
  `aria-*` stay valid. A typed name (`<div ${Hooks.flash}>`) is a compile-time
  constant. `RailsInlineMarkup` puts its text into the tag before any other
  check, so it gets the rules of a written name (`RHX2044` rejects any other
  value).
- **`@:railsTemplateAst` method bodies.** The body must be one `return` of HHX
  markup. A statement before the `return` is a compile error, because it would
  not exist in the generated ERB. The same rule covers a block used as a node,
  an `HtmlNode.If` branch, an `HtmlNode.For` render function, and the body of
  a view-local helper that the template calls
  (`RailsTemplateStatementPolicy`). The compiler rejects the statement and
  does not lower it to `<% ... %>`, because template locals have no scope or
  sink checks yet.

Evidence: `npm run test:rails-literal-escaping` renders the generated ERB with
stdlib ERB and Erubi, evaluates the generated migration, routes, model, and test
against recording stubs, and compares each resulting string with the Haxe source
text. Route and model regexes must have the expected source, match the literal
Haxe text, and start no shell command. The `rails_literal_escaping` snapshot
records the escaped output.

Runtime values are a separate subject. `<%= expr %>` output is escaped by Rails
at render time. HTML escaping is the wrong protection in some places, and the
next section covers those.

## Sinks That HTML Escaping Does Not Protect

`reflaxe.ruby.rails.RailsTemplateSinkPolicy` checks every `@:railsTemplateAst`
body and every view-local markup helper before ERB is written. The check uses
the typed `HtmlNode`/`HtmlAttr` tree, so HHX markup and hand-built nodes follow
the same rules.

| Sink | Accepted without an escape hatch | Rejected | Escape hatch |
| --- | --- | --- | --- |
| `<script>` and `<style>` bodies | Literal text, also inside `<if>` and `<for>`. | `${...}` and every helper tag. | None. Use `<javascript_tag>` or a `data-*` attribute. |
| `<javascript_tag content=...>` | A string literal or a constant. | Any other expression. | `TrustedScript.unchecked(value)` |
| `on*` attributes | A string literal or a constant. | Any other expression. | `TrustedScript.unchecked(value)` |
| URL attributes and `<link_to>`/`<button_to>`/`<form_with>` URLs | A literal without `javascript:`/`vbscript:`, a route helper, a literal-prefixed path that fixes the origin (`"/todos/" + slug`, `"/" + id` for a number), a route helper with a recorded path before a value (`Routes.todosPath() + "/" + slug`), a non-string value, `SafeUrl.checked(value)`. | An arbitrary `String` or `Dynamic` expression; a literal script URL; `"/" + value`, `"//host" + value`, and `routeHelper() + value` for a `String` value when the helper can return `/`. Warning `RHX2041`: `"https://host" + value`, `rootPath() + "/notes"`, `(archived ? "todo" : "note") + "-" + value`. | `SafeUrl.unchecked(value)` |
| Page content: `<link rel="stylesheet" href>`, `<iframe>`/`<frame>`/`<embed>` `src`, `<object data>`, `<base href>`, `<turbo_frame src>`, `<turbo-stream-source src>`, and `href` on `<stylesheet_link_tag>` | The forms of a URL attribute that fix the host, also inside `SafeUrl.checked(...)`. | `SafeUrl.checked(value)` of another value in a stylesheet, `<base>`, or a Turbo element, and every form that a URL attribute rejects. Warning `RHX2041`: `SafeUrl.checked(value)` in a frame, `<object>`, or `<embed>`, or on a `<link>` with `rel=${...}`; a `SafeUrl` of unknown source. | `SafeUrl.unchecked(value)` |
| `<meta http-equiv="refresh" content=...>` | A literal, a number, or a literal delay before a URL that fixes the host or a `SafeUrl`: `"0;url=" + Routes.todosPath()`. | Nothing. Warning `RHX2041`: every other `String`. | `SafeUrl.unchecked(value)` after the delay |
| SVG `<set>` and `<animate>` with `attributeName="href"` or `"xlink:href"`: `to` and `from` | The same forms as a URL attribute. | An arbitrary `String` or `Dynamic` expression; a literal script URL. Warning `RHX2041`: each other form that a URL attribute rejects or warns about, and a `String` when `attributeName` is `${...}`. | `SafeUrl.unchecked(value)` |
| `values` of the same animations, a list with `;` between the URLs | A literal with no script URL, a number between literals, and a conditional of literals. | A `String` expression, also after a literal prefix and also `SafeUrl.checked(value)`; a script URL in a literal. Warning `RHX2041`: a `String` when `attributeName` is `${...}`. | `SafeUrl.unchecked(value)`, or one `<set>` with `to=${SafeUrl.checked(value)}` for each URL |
| `<highlight sanitize=${false}>` | A literal `text`. | A non-literal `text`. | None. Keep the default sanitizer. |
| `<script src=...>`, `<script href=...>` in SVG, and `<javascript_include_tag src=...>` | A string literal or a constant. | Any other expression, including a `SafeUrl`. | `TrustedScript.unchecked(value)` |
| `<image_tag>`, `<picture_tag>`, `<audio_tag>`, `<video_tag>`, `<favicon_link_tag>`, `<preload_link_tag>` sources and the `<auto_discovery_link_tag>` URL | The same forms as a URL attribute. | An arbitrary `String` or `Dynamic` expression; a literal script URL. | `SafeUrl.unchecked(value)` |
| `style` attributes | A string literal or a constant; `SafeCss.declarations({...})`. | Any other expression, including a concatenation with a literal prefix. | `SafeCss.unchecked(value)` |
| `srcdoc` attributes | A string literal or a constant. | Any other expression. | None. Use `src` with a Rails route. |
| `srcset` and `imagesrcset` attributes | A string literal with no script-scheme candidate; `SafeSrcset.candidates([...])`. | Any other expression; a literal candidate with `javascript:`/`vbscript:`. | `SafeSrcset.unchecked(value)` |

A URL that only shows or links to something keeps the URL rule: `<a>` and
`<area>` `href` and `ping`, `<img>`, `<video>`, `<audio>`, `<source>`, `<track>`,
`<input type="image">`, `poster`, `cite`, `background`, and SVG `<image>` and
`<use>`. Browsers load the external file of an SVG `<use>` from the same origin
only. `<link rel="preload">`, `modulepreload`, and `icon` also keep it: a preload
fetches a file and does not run it. No current browser loads
`<link rel="import">`.

`<turbo_frame src>` is page content and not a link. Turbo fetches the URL from
any host, puts the answer into the page, and runs its scripts.

Three constructors have runtime behavior. Each compiles to one Ruby expression
in the template, with no RailsHx runtime module.

`SafeUrl.checked(value)` is a scheme allow-list:

```erb
<a href="<%= (website).to_s.then { |url| url.match?(/\A(?:https?:|mailto:|tel:|\/|#|\?)/i) ? url : "#" } %>">
```

`SafeCss.declarations({color: locals.accent})` writes the property name as
literal text and filters the value. A value passes only when it contains ASCII
letters, digits, `_`, spaces, and `.,%+-#`. Any other value renders empty,
which makes that one declaration invalid CSS, so the browser ignores it:

```erb
<p style="<%= "color: #{(accent).to_s.then { |css| css.match?(/\A[\w .,%+\-#]*\z/) ? css : "" }};" %>">
```

`SafeSrcset.candidates([{url: SafeUrl.checked(locals.image), descriptor: "2x"}])`
percent-encodes whitespace and commas in the URL, because those characters
separate candidates:

```erb
<img srcset="<%= "#{(...).to_s.gsub(/[\s,]/) { |char| "%" + char.ord.to_s(16).upcase.rjust(2, "0") }} 2x" %>">
```

The `unchecked` constructors are erased: the generated ERB contains only the
value. Search for `TrustedScript.unchecked`, `SafeUrl.unchecked`,
`SafeCss.unchecked`, and `SafeSrcset.unchecked` to audit an app.

### Values Printed Inside `${...}`

`reflaxe.ruby.rails.RailsTemplateExpressionLowering` owns the rules for a
value that the compiler prints inside an ERB tag. None of them adds an escape
hatch, and the sink rules above read the typed tree first, so they still apply.

| Value | Result |
| --- | --- |
| String `+`, such as `"/todos/" + id` | One Ruby interpolated string, `"/todos/#{id}"`. Literal text is quoted as one piece, so `#{`, `#@`, `#$`, and `%>` in a literal stay inert next to a value. At a URL sink the concatenation must still start with a literal scheme or path prefix. |
| String or Array member, such as `name.toUpperCase()` | The Ruby of ordinary code, `name.upcase()` or `HXRuby.string_substr(name, 1)`. A String result is never `html_safe`, also for an `html_safe` receiver, so ERB escapes it. At a URL sink the call is an arbitrary String expression and is rejected. |
| Operators, such as `!(owner \|\| admin)` | The Ruby text keeps the grouping of the Haxe tree. `RailsTemplateCode` adds the parentheses that Ruby needs, also for the argument of an inlined helper, so a guard never shows its content to a user that the Haxe condition excludes. Versions through 1.43.9 dropped them (`haxe_ruby-5ef1.58`). |
| `HtmlNode` value as a direct child, such as `${H.javascriptTag("...", [])}` | Lowered as the same node as the HHX tag (`<%= javascript_tag "..." %>`), with the sink rules of that tag. |
| `HtmlNode`/`HtmlAttr` value in a text or attribute expression | Compile error. It is compile-time markup, and no Ruby constant exists for it. |
| Static call on an `@:rubyNoEmit` type that has no `@:native` name, or a static call that returns `HtmlNode` | Compile error. The receiver would be a missing constant when Rails renders the template. |

A model registry ref (`Todo.f.title`, `Todo.fields.title`, `Todo.titleField`,
`Todo.attachments.cover`, an association ref) follows the same fail-closed
rule, in `reflaxe.ruby.rails.RailsTemplateRefPolicy`. The ref is a
compile-time name: a field tag reads the Rails name from it
(`<text_field name=${Todo.f.title} />` emits `:title`), and the registry has
no Ruby form. The ref types unify with `String`, so Haxe accepts one as a
label or as text. The compiler rejects it there, because the template would
print the Haxe path as Ruby (`form.submit Todo.f.title`): a `NameError` at
render time, or a call on an unrelated Ruby constant of that name.

| Position | Result |
| --- | --- |
| Label of `<submit>`, `<field_label>`, `<link_to>`, `<button_to>`, `<submit_tag>`, `<button_tag>`, `<mail_to>`, `<phone_to>`, `<sms_to>`, `<time_tag>` (`text=...` or child expression) | Compile error that names the tag and the ref. Pass the label as a String. |
| Element text, a printed attribute value, a helper argument, or an operand of a larger expression | Compile error from the template printer. |
| An attribute that takes a ref, such as `name=` of the form field tags | Unchanged: the Rails name. |

The negative fixtures `InvalidRefLabel*Main` and `InvalidRefPrinted*Main` and
the exact-ERB check of `views.StringLabelView` in
`npm run test:rails-literal-escaping` cover this rule.

A static call on an extern, on a type with `@:native`, or on a class that the
compiler emits is still printed as a normal Ruby call. The negative fixtures
`InvalidExpressionMarkupValueMain`, `InvalidExpressionNoEmitCallMain`, and
`InvalidSinkHrefConcatMain` and the `_expressions` render check in
`npm run test:rails-literal-escaping` cover these rules.

Known limits:

- The rules cover RailsHx-owned HHX only. This boundary is deliberate.
  Rails-owned ERB that Haxe consumes through `Template.existing(...)`,
  `Template.external(...)`, or `Component.existing(...)` stays Rails source:
  the compiler checks the path and the type of the locals, and does not read
  the ERB body. A typed local that Haxe passes is an ordinary Ruby value in
  that file, so `raw`, `html_safe`, `style="<%= ... %>"`, and unchecked URLs
  there are the responsibility of the Rails owner and of Rails tools such as
  Brakeman. The sink rules start to apply when the template moves to HHX.
- A script source that is a literal is not checked against a host list, and
  no typed asset-pipeline reference exists yet. A literal names the file that
  the author chose.
- The content rule fixes the host and not the file. `"/themes/" + value` with a
  value such as `../uploads/x.css` still selects another file of the same host.
  The same holds for a frame. Use a route helper, or a literal for each choice.
- `SafeUrl.checked` is still accepted where a form sends its data (`action`,
  `formaction`, `<form_with url>`, `<button_to url>`). A user-chosen URL there
  receives the form fields and, for a Rails form, the authenticity token. Use a
  route helper for a form.
- A `<link>` with `rel=${...}` can become a stylesheet at render time, so a
  `SafeUrl.checked` URL there is a warning. `rel="stylesheet"` that is passed as
  an extra attribute to `<favicon_link_tag>` or `<preload_link_tag>` is not
  read.
- `ping` holds a list of URLs with spaces between them, so a value after a safe
  prefix can add another URL.
- An SVG animation is checked only when the markup shows its `attributeName`. In
  a hand-built attribute array that is not a literal, the compiler sees no
  `attributeName` and checks nothing. `by` is not checked: Chromium 151 ignores it
  for `href`.
- A route with a glob directly after the first slash (`get "/*page"`) returns
  `//evil.example` for the argument `/evil.example`, because Rails does not
  escape `/` in a glob. A `String` argument of such a `*_path` helper has the
  warning `RHX2041`, an error with `-D reflaxe_ruby_strict_url_origins`. A number
  and a value after a literal (`"docs/" + value`) have none. The check needs
  `@:railsRoutePath`, so it does not see a hand-written extern.
- A literal prefix must fix the origin at URL sinks and media sources. A value
  that starts with `/` or `\` would turn `"/" + value` into a
  protocol-relative URL (`//host/...`), so the compiler rejects a `String`
  value after a lone `"/"`, after a `"//host"` literal that does not end its
  host, and after a route helper that can return `/` with nothing or only `"/"` between them
  (`root_path` returns `/`). A number is accepted after `"/"`. The fix is a
  compile error and not an encoding of the value, because the typed forms
  already exist: a longer literal segment, a route helper that takes the
  value, or `SafeUrl.checked(...)` when another host is intended.
- The compiler knows the path of a route helper only from `@:railsRoutePath`,
  which `hxruby:gen:routes` writes into `Routes.hx`. The metadata is as old as
  the last run of that task, like the helper names. A helper without it, such as
  a hand-written extern, a Devise route carrier, or a `Routes.hx` of an earlier
  release, can return `/`: a `String` value directly after it or after a lone
  `/` stays an error, and `helper() + "/notes/" + value` is accepted without a
  warning. Only `root_path` counts as `/` without the metadata.
- A conditional whose text and the literal after it spell a script scheme, such
  as `(raw ? "javascript" : "app") + ":" + value`, is an error. Releases before
  this rule accepted it.
- A host that the source leaves open is a warning (`RHX2041`) and not an error in
  major 1. `-D reflaxe_ruby_strict_url_origins` makes it an error.
- `SafeCss.declarations` rejects CSS functions (`calc(...)`, `rgb(...)`,
  `var(...)`), quoted strings, and `!important` in a value. Write those parts
  as literal CSS in a class, or pass the number alone and keep the function in
  a stylesheet through a custom property.
- `SafeSrcset.candidates` takes a route-helper URL only through `SafeUrl`.
- `srcdoc` has no escape hatch, because RailsHx has no trusted-HTML type.
- `SafeUrl.checked` rejects relative URLs with no leading `/`, because their
  first segment could spell a scheme.

## Required Gates

Run these when changing escape-hatch behavior:

```bash
npm run test:strict-boundaries
npm run test:sql-string-policy
npm run test:rails-literal-escaping
npm run test:rails-output-ownership
npm run test:negative
npm run test:snapshots
npm run test:todoapp-rails
npm run test:rails-interop
npm run test:rails-adopt-generator
npm run test:rails-generators
npm run ci:release-contracts
```

Use `npm run test:rails-runtime` and `npm run test:todoapp-production` when the
escape touches Rails runtime behavior, generated Rails app shape, migrations,
autoloading, or production assets. Run `npm run test:action-controller-params`,
`npm run test:action-cable`, and `npm run test:action-mailer` with
`REQUIRE_RAILS=1`, plus `npm run test:routes-dsl`, when a change affects which
methods of a Rails artifact are public.

## Current Decision

RailsHx production readiness is no longer blocked by unnamed escape hatches:
the current escape hatches are named and auditable. New RailsHx work should not
add another unsafe boundary unless this document is updated, a bead is filed,
and the API name makes the risk obvious.
