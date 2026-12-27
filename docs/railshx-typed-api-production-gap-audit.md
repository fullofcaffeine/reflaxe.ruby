# RailsHx Typed API Production Gap Audit

This audit tracks typed Rails API gaps that block production readiness. It is not
a wish list: P0/P1 rows below must either be implemented, explicitly deferred
with a safe escape hatch, or linked to a bead before RailsHx can be called
production-ready.

Tracking gate: `haxe.ruby-bjv.3` (closed).

Every `haxe.ruby-*` bead in the two tables below, and `haxe_ruby-hjm.7`, is
closed. Each one records the bead that closed a production blocker; it does not
track the remaining breadth. The Production gap column lists that breadth,
which is not a production blocker. Where a row also names an open
`haxe_ruby-*` bead, that bead tracks the item. Every other item is untracked
until an app needs it; it then gets a bead under the RailsHx breadth epic
`haxe_ruby-5ef1`.

## Audit Rules

- Rails remains the output contract. Typed Haxe APIs should lower to normal
  Rails Ruby, ERB, migrations, importmap assets, tests, and runtime behavior.
- Prefer typed refs/builders/macros for behavior-bearing Rails names: fields,
  associations, params keys, template refs, route helpers, Turbo targets,
  stream names, and ActionCable params/payloads.
- Strings are acceptable only when they are the Rails-native representation and
  are checked at compile/generator time, or when they are an explicit named
  escape hatch.
- SQL-bearing APIs must not be added as casual strings. Each API needs a typed
  builder/default, checked literal subset, or explicit audited escape hatch as
  defined in [RailsHx SQL And String-Bearing API Policy](railshx-sql-string-policy.md).
- Missing filesystem-backed inputs must fail closed: templates, RBS files,
  Ruby source files, route dumps, and generator-discovered contracts.
- Runtime confidence matters: production surfaces need static compiler tests
  plus Rails runtime, request, browser, or production dogfood coverage where the
  behavior depends on Rails.

## Production Blocker Beads

| Bead | Priority | Surface | Required outcome |
| --- | --- | --- | --- |
| `haxe.ruby-bjv.3.1` | P1 | ActiveRecord queries, scopes, transactions | Covered: typed production query spine, scopes, transactions, locking, association-aware criteria, nested joins/includes, and SQL-bearing policy integration. |
| `haxe.ruby-bjv.3.2` | P1 | Models, associations, validations, migrations | Broader typed Rails model metadata and migration/schema evolution coverage, including constraints, indexes, reversible operations, and destructive-operation policy. |
| `haxe.ruby-bjv.3.3` | P1 | Controllers, routing, request lifecycle | Production ActionController coverage for filters, redirects, respond_to-style flows, request variants, rescue/auth seams, and route/controller validation. |
| `haxe.ruby-bjv.3.4` | P1 | HHX, ActionView, forms, components | Broader HHX helper/form/component/layout coverage with typed collection locals, slots, content_for/yield, and Rails-owned ERB interop. |
| `haxe.ruby-bjv.3.5` | P1 | ActionMailer, ActiveJob, ActiveStorage | Runtime-backed production slices for mailers, jobs, attachments, previews/tests, adapter/test-helper behavior, and storage helpers. |
| `haxe.ruby-bjv.3.6` | P1 | Turbo, Turbo Streams, ActionCable | Typed Hotwire/realtime APIs plus browser/runtime/channel coverage for stream names, targets, payloads, params, and subscriptions. |
| `haxe.ruby-bjv.3.7` | P1 | SQL and string-bearing APIs | Shared policy for typed defaults, checked literals, and explicit escape hatches across queries, migrations, templates, routes, Turbo, and external Rails paths. |

## Surface Audit

| Surface | Current state | Production gap | Bead |
| --- | --- | --- | --- |
| ActiveRecord flat criteria | `where`, `rewhere`, `findBy`, and `exists` check flat and nested association model columns and value types; `where(predicate)` / `whereNot(predicate)` cover typed Arel-backed field predicates. | Production blocker closed. Future relation-aware named criteria can be designed as an ergonomic follow-up if dogfood needs them. | `haxe.ruby-bjv.3.1` |
| ActiveRecord relation chains | Common chains exist: `all`, `none`, `distinct`, `select`, `or`, `merge`, `order`, `reorder`, `limit`, `offset`, `first`, `last`, `toArray`, `where.not`, `preload`, `eager_load`, `left_joins`, `strict_loading`, `unscope`, `only`, `except`, `and` and `or` of two comparisons, subqueries through `whereAssociationIn`, transactions, pessimistic locking, and a typed `StaleObjectError`. A query that uses an unjoined association is error `RHX2049`. | Production blocker closed. `references` has no typed form; `eagerLoad` makes the same join. | `haxe.ruby-bjv.3.1`; `haxe_ruby-5ef1.42` |
| Projections/grouping/aggregates | Single-field `pluck`, named `Projection.pluck`, grouped aggregate `Projection.group`, `Group.count`, `Group.countHaving`, typed aggregate predicates, min/max/sum/average slices, and fluent field expressions exist. `Projection.pluck`, `Projection.group`, `Projection.aggregate`, and `Group.count` take columns of joined models, with nullable values for a left join and for no rows. A group key can have every column type. | Production blocker closed. SQL functions other than `lower` and the aggregates have no typed builder. | `haxe_ruby-5ef1.42` |
| Scopes | `@:railsScope` and `@:railsDefaultScope` keep typed Haxe static methods while emitting Rails `scope` / `default_scope` macros; ordinary static methods remain available for class helpers. | Production blocker closed. Richer merging/default-scope policy and broader runtime coverage can be follow-up breadth. | `haxe.ruby-bjv.3.1` |
| Model metadata | Initial columns, associations with typed dependent/inverse/through/foreign-key/primary-key/counter-cache/touch/polymorphic options, `@:acceptsNestedAttributes` with typed nested writes, validations including presence/length/format/inclusion/exclusion/numericality/uniqueness plus allowBlank/allowNil options, enums, callbacks dogfooded in the canonical todoapp, and schema metadata exist. | Additional validation options, custom validators, STI decisions, polymorphic `source_type`, scopes from associations, and callback coverage need audit-driven expansion. | `haxe.ruby-bjv.3.2`; `haxe_ruby-5ef1.4`, `haxe_ruby-5ef1.27` |
| Migrations | Create-table with typed id/id-type/primary-key/comment/temporary options, initial change-table bulk blocks for typed column/default/null changes, column/index rename, column/reference/index add/remove, guarded table-block foreign-key, unique-constraint, and exclusion-constraint add/remove including guarded constraint forms, check-constraint add/remove, guarded add-index, guarded remove-index with DDL options, and timestamp add/remove, production snapshot operations, known table/column/index/FK validation, typed string/text/numeric/date/time/binary/json columns, typed reference and join-table id types, typed reference comments/index/foreign-key options including deferred validation and polymorphic FK rejection, typed column comments, typed index comments, using methods, index types, guarded concurrent index algorithms through `disableDdlTransaction`, MySQL index lock modes, operation-level MySQL DDL algorithms/locks for add/change/remove/rename column and remove-index operations, prefix lengths, opclasses, ordered columns, include columns, and nulls-not-distinct options, reversible comment changes, typed timestamp add/remove, typed join table create/drop, checked extension enable/disable, checked schema create/drop/rename, checked enum create/drop/add/type/value rename, checked column bounds, idempotent create/drop tables, idempotent add/remove columns/references, typed reversible column removal, typed reversible bulk column removal, named reference foreign keys, named/idempotent indexes, named/idempotent index removal, reversible index renames, checked index enable/disable, typed default/null backfill changes, named/idempotent/deferrable foreign keys and named/idempotent foreign-key removal, deferred FK/check validation including table-block validation commands, composite add/remove indexes, safe named/idempotent check constraints, generic named constraint validation/removal, checked unique constraints including idempotent creation/removal and using-index conversion, checked exclusion constraints including idempotent creation/removal, rename/change-null, reversible destructive operations, external tables, migration version metadata, explicit SQL/data rollback, and generator `--from-schema db/schema.rb` validation for current-schema add/remove snapshots exist. | Richer change-table subcommands and data-migration helpers remain follow-up breadth (typed per-row backfill is `haxe_ruby-5ef1.25`). The `haxe_ruby-zsf` planning bead is closed; the migration-adoption chain it created (ownership transfer, PostgreSQL and MySQL qualification, support claims) is tracked in `haxe_ruby-w7fn`. | `haxe.ruby-bjv.3.2`, `haxe.ruby-bjv.5.2`, `haxe.ruby-bjv.6.2` |
| Controllers/params | Typed strong params, request/response facades including `RequestFormat`, accepted/negotiated `accepts`/`formats`, ordered `negotiateMime([Mime.*])`, content/media type helpers, `RequestVariant` predicates, typed `request.setVariant([RequestVariantToken.*])`, contextual `lifecycle` declarations for filters, `rescue_from`, and `protect_from_forgery`, status tokens, `respond_to` format collector, typed `send_file`/`send_data` and `fresh_when`/`stale?` options, flash/session/cookies, template rendering, and a focused Rails request runtime lane exist. | Production blocker closed for common controller request/response lifecycle coverage. Future breadth such as auth hooks beyond the current DeviseHx strict-filter checks, streaming responses beyond file/data sends, and custom CSRF strategies should be separate follow-up beads when needed. | `haxe.ruby-bjv.3.3` |
| Routes | Route helper generation supports named routes, nested/resource params, namespaces, member/collection routes, optional segments, globs, and mount-like rows. | Full route/controller/action verification, engines/mounts, constraints, defaults, and route-driven adoption workflows need production hardening. Route DSL and parity breadth is tracked in `haxe_ruby-5ef1.43`; engine route helpers in `haxe_ruby-5ef1.6`. | `haxe.ruby-bjv.3.3`, `haxe.ruby-bjv.5`; `haxe_ruby-5ef1.43`, `haxe_ruby-5ef1.6` |
| HHX/ActionView | HHX templates, typed locals, partials, components, route/helper calls, forms, typed search/email fields, typed form select options, typed form field errors, layout helpers, slots, and raw ERB escape are implemented as initial slices. | Collection rendering, Rails helper breadth, remaining form builder options, accessibility helper breadth, `content_for`/layout edge cases, component ergonomics, and richer external-template validation need production coverage. `fields_for` is `haxe_ruby-5ef1.4`. | `haxe.ruby-bjv.3.4`; `haxe_ruby-5ef1.4` |
| ActionMailer | Initial typed mailer class/template/preview slice exists, including generated Rails runtime coverage for multipart HTML/text body rendering, headers, typed string/hash/inline attachments, `deliver_now`, typed `deliverLater()` ActiveJob enqueue handles, `@:railsMailerParams` parameterized `.with(...)` wrappers, `params[:key]` reads, and loading a generated `ActionMailer::Preview`. | Unusual attachment shapes and richer mailer/job scheduling/options need implementation and runtime coverage, tracked in `haxe_ruby-5ef1.6`. | `haxe.ruby-bjv.3.5`, `haxe.ruby-if3`, `haxe.ruby-4tx`; `haxe_ruby-5ef1.6` |
| ActiveJob | Typed job/enqueue slice exists, including contextual lifecycle lowering and a generated Rails `ActiveJob::TestHelper` runtime lane for queue/enqueue/perform, serialization/deserialization, retry re-enqueue behavior, and discard tracking through Rails' test adapter. | Adapter-specific behavior beyond the test adapter, richer queue naming policy, and third-party adapter failure diagnostics remain app-owned unless a future typed adapter API is justified. | `haxe.ruby-bjv.3.5`, `haxe.ruby-71o`, `haxe.ruby-ox5` |
| ActiveStorage | Initial typed attachment refs exist, including generated Rails runtime coverage for ActiveStorage tables, test disk service, blob signed-ID attach, typed `io`/`filename`/`content_type` hash attachables, typed blob metadata/direct-upload facades, direct-upload file field rendering, download/read, and purge for one and many attachments. | Attachment validations, variants/previews, analyzer hooks, and richer attachable builders need production design and coverage, tracked in `haxe_ruby-5ef1.6`. | `haxe.ruby-bjv.3.5`, `haxe.ruby-cfj`, `haxe.ruby-9sl`, `haxe.ruby-33p`; `haxe_ruby-5ef1.6` |
| Turbo/Hotwire | Typed Haxe client helpers, initial server-side Turbo stream helpers, and todoapp browser coverage exist. | Broader frame/stream helper coverage, morph/refresh semantics, Turbo form failure paths, and browser assertions need production hardening. | `haxe.ruby-bjv.3.6`, `haxe.ruby-7bx` |
| ActionCable | Typed channel/subscription slice exists, including params, streams, broadcast payloads, typed JS consumers/actions, committed generated Ruby snapshots, and generated Rails `ActionCable::Channel::TestCase` runtime coverage for subscribe/stream/reject/unsubscribe/perform/broadcast. | Connection identifiers, richer auth seams, and broader client callback/runtime behavior need hardening. A browser run of the typed client is `haxe_ruby-5ef1.20`. | `haxe.ruby-bjv.3.6`, `haxe.ruby-tke`; `haxe_ruby-5ef1.20` |
| ActiveSupport instrumentation | Typed event names/payloads, `subscribe`/`monotonicSubscribe`/`unsubscribe`, and an opaque `Subscription` handle exist; see the [instrumentation guide](railshx-instrumentation-guide.md). | Error handling, namespace conventions, and production observability integration are not production blockers and are not tracked; file a bead under `haxe_ruby-5ef1` if dogfood needs them. | none |
| ActiveSupport temporal APIs | `RailsTime`, `TimeZone`, and `TimeWithZone` cover current/application-zone lookup, strict construction/parsing, common reads, formatting, native Time conversion, and seconds arithmetic. | Permissive parsing, global/scoped zone mutation, ActiveSupport durations/calendar arithmetic, ambiguous-local-time controls, and legacy DateTime interop remain outside the bounded modern slice. | `haxe_ruby-hjm.7`; follow-up as needed |
| Gradual adoption | Mixed Ruby/ERB/Haxe examples and generator-assisted service/template/extension contracts exist. | `haxe.ruby-bjv.6` closed the production interop blockers. Remaining inference breadth (a `hxruby:gem-layer` generator, installed-gem RBS discovery, richer RBS shapes) is tracked in `haxe_ruby-5ef1.44`, and migration adoption in `haxe_ruby-w7fn`. | `haxe.ruby-bjv.6`; `haxe_ruby-5ef1.44`, `haxe_ruby-w7fn` |

## SQL And String-Bearing Policy

The detailed policy lives in
[RailsHx SQL And String-Bearing API Policy](railshx-sql-string-policy.md).
Every new string/SQL-bearing RailsHx API must classify itself as a typed
default, checked literal, or explicit escape hatch before implementation.

`npm run test:sql-string-policy` guards canonical RailsHx examples against
casual raw query strings such as `.where("...")` or `.order("...")`.

## Current Readiness Summary

RailsHx has a stable typed CRUD spine and production dogfood lane within the
documented `1.x` scope. The production-blocking API gaps covered by this audit
have been closed or reclassified with typed escape hatches. Remaining work is
breadth and hardening:
adding more Rails surface area without making app authors fall back to
`Dynamic`, unchecked strings, raw SQL, or `__ruby__` for ordinary work.

New production blockers should be filed as explicit follow-up beads with the
same audit standard before widening the supported contract.
