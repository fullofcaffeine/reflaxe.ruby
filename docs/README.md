# haxe.ruby Docs

This repo has one compiler pipeline with multiple authoring layers:

- **RubyHx** covers pure Ruby output, Ruby std/runtime support, gem interop, Ruby extension APIs, and framework-independent Haxe-to-Ruby authoring.
- **RailsHx** is the Rails-first layer: typed ActiveRecord, ActionController, ActionView/HHX, generators, migrations, Turbo/importmap, tests, and Rails-native app workflows.

Both selective Ruby-first adoption and Haxe-first authoring are supported.
Haxe-first projects can keep nearly all owned library or application source in
Haxe/HHX while using generated Ruby with the normal runtime, gems, Rails, and
deployment ecosystem.

RailsHx is a first-class citizen, not a separate backend. Rails remains the runtime owner for `db:migrate`, `test`, Zeitwerk, assets, and app boot. RailsHx owns typed Haxe source, compile-time validation, generated Rails artifacts, and the developer UX around those artifacts.

Future Ruby framework layers should reuse the same split: add typed std/macros/generators for the framework, emit framework-native Ruby artifacts, and keep framework runtime tasks owned by the framework. Those layers can live here if they share compiler/runtime code tightly, or in separate repos that consume `reflaxe.ruby`/`hxruby`.

This index has three parts. **App authors** start with the first part.
**Operations and release** is for people who install, upgrade, or publish.
**Contributors and history** is for people who change the compiler, and for
design records.

## For App Authors

### Start Here

- [Why RubyHx](why-rubyhx.md): what it is, what RailsHx catches that plain
  Rails finds at run time, comparisons, coding agents, trade-offs, and how to
  evaluate it.
- [Getting Started](getting-started.md): prerequisites, `npm run hello`,
  compile times to expect, supported Haxe versions, compiler defines, Ruby
  interop, RailsHx setup, and generator entrypoints.
- [Add RailsHx To An Existing Rails App](add-railshx-to-an-existing-app.md):
  a linear path from the release files to the first typed controller and HHX
  view, with the expected result of each step and the rough edges of today.
- [Working With Coding Agents](agent-workflow.md): the edit-check-fix loop,
  how to read a compile error, common slips, escape hatches to avoid, and
  current limits.
- [Strict Types For App Code](strict-types.md): the opt-in rule that rejects
  `Dynamic`, `cast`, `untyped` and `Reflect` in app source.
- [Machine-Readable Diagnostics And Codes](diagnostic-codes.md): the
  `FORMAT=json` document of `hxruby:check`, its JSON Schema, and the stable
  `RHX` codes.
- [Diagnostic Examples](diagnostic-examples.md): one mistake, its compiler
  message, and the correct code, for each code that one compile can show and
  for common Haxe type errors. The page is generated from real compiles.
- [Packages And Installation](packages-and-installation.md): verified release
  ZIP/gem consumption, Haxelib and Ruby package contracts, and client/DeviseHx
  packaging boundaries.
- [Compatibility Matrix](compatibility-matrix.md): supported Haxe, Node, Ruby,
  and Rails versions, and the verified platform.
- [Debugging Generated Applications](debugging.md): compiler diagnostics,
  the Haxe lines in Ruby and Rails errors, `hxruby:trace`, and ownership
  provenance.
- [Ruby Profiles](profiles.md): `ruby_first` vs `portable`.
- [String Index Units](string-index-units.md): every String position and length counts code points, in both profiles.
- [Compiler Metadata](compiler-metadata.md): the `@:ruby*` and `@:rails*`
  metadata reference.
- [Support And Maintenance](../SUPPORT.md): public issue and security channels,
  single-maintainer scope, review cadence, release authority, and companion
  ownership.

### Ruby Interop And Standard Library

- [Ruby Callable And Method ABI](ruby-callable-abi.md): typed blocks, keyword/rest arguments, method values, forwarding, definitions, and diagnostics.
- [Ruby Extension Interop](ruby-extension-interop.md): typed `include`, `extend`, monkey patches, externs, and metaprogramming-heavy library adoption.
- [Ruby Stdlib Facades](ruby-stdlib-facades.md): authoring typed `ruby.*` facades over Ruby stdlib APIs.
- [Ruby Stdlib Coverage Catalog](ruby-stdlib-coverage.md): packaged Ruby core/default/bundled/platform inventory and bounded facade evidence.
- [Modern Temporal APIs](temporal-apis.md): choosing `Time`, `Date`, strict
  parsing, and Rails `TimeZone`/`TimeWithZone` while keeping legacy `DateTime`
  outside the canonical path.
- [Deterministic RBS-To-Haxe Generation](rbs-to-haxe-generator.md): checked
  precise-or-omitted extern generation, deterministic output, and review limits.

## RailsHx Guides

- [RailsHx Skeleton And Todoapp Tutorial](railshx-skeleton-and-todoapp-tutorial.md)
- [Generator Workflows](railshx-generator-workflows.md): app-facing generator commands, generated artifacts, runtime handoff, diagnostics, and CI gates.
- [Development Loop](railshx-development-loop.md): one-command Rails startup,
  checked HXML input discovery, change-aware server/client rebuilds, debounce,
  and watcher tuning.
- [Typed Views And HHX](railshx-typed-views.md): TSX-like Haxe view
  authoring, compile-time checks, Rails-native ERB output, advantages, and
  honest limits.
- [Client JavaScript And Genes](railshx-client-javascript.md): the separate
  browser build, Genes versus the stock Haxe JavaScript emitter, Rails
  importmap integration, ownership, and tradeoffs.
- [Gradual Adoption](railshx-gradual-adoption.md): mixing existing Ruby/ERB with Haxe/HHX.
- [Generated Artifact Ownership](railshx-generated-artifact-ownership.md): manifest/header safety and overwrite policy.
- [Gem Layers](railshx-gem-layers.md): wrapping installed Ruby gems through typed contracts and reusable companion packages such as DeviseHx.
- [RailsHx Testing Strategy](railshx-testing-strategy.md): Rails-specific snapshots, smoke tests, runtime seams, and Playwright.
- [Haxe-Authored Testing Design](railshx-haxe-authored-testing-design.md)

## RailsHx API Areas

- [ActiveRecord Query Guide](railshx-query-guide.md)
- [Controller Guide](railshx-controller-guide.md)
- [Translations Guide](railshx-translations-guide.md): typed texts of the locale files.
- [Cache Guide](railshx-cache-guide.md): cached parts of a page and typed cached values.
- [JSON API Guide](railshx-json-guide.md): responses and request bodies with the shape of a typedef, for a server and its clients.
- [Components Guide](railshx-components-guide.md)
- [Turbo Guide](railshx-turbo-guide.md)
- [ActionCable Guide](railshx-action-cable-guide.md)
- [ActionMailer Guide](railshx-action-mailer-guide.md)
- [ActiveJob Guide](railshx-active-job-guide.md)
- [ActiveStorage Guide](railshx-active-storage-guide.md)
- [Instrumentation Guide](railshx-instrumentation-guide.md)
- [Engines And Plugins Guide](railshx-engines-plugins-guide.md)
- [Exact Migration Removals](railshx-exact-migration-removals.md): index and foreign-key removals that Rails can reverse.
- [Migration Adoption Authority](railshx-migration-adoption-authority.md): how an existing Rails migration moves to RailsHx ownership.
- [SQL String Policy](railshx-sql-string-policy.md)
- [Escape Hatch Security Audit](railshx-escape-hatch-security-audit.md)

## Examples

- [`examples/README.md`](../examples/README.md): index of every example, grouped as
  language tour, compiler fixtures, and Rails and Ruby interop, with the mistake
  each one prevents.
- `examples/hello_world`: smallest pure Ruby compile/run path.
- `examples/rubyhx_cli`: maintained multi-file Haxe-first library/CLI with
  filesystem input, typed JSON, failure paths, a handwritten Ruby consumer, and
  an isolated installed-package compile/run contract.
- `examples/ruby_callable_abi`: canonical pure RubyHx callable ABI example,
  including a handwritten Ruby consumer and runtime-free generated calls.
- `examples/ruby_interop` and `examples/ruby_extensions`: consuming and authoring Ruby APIs from Haxe.
- `examples/active_support_facades`: typed facades over Ruby/Rails extension-style APIs.
- `examples/rails_routes_dsl`: focused Haxe-owned Rails route DSL fixture with
  committed `config/routes.rb` and route-manifest snapshots.
- `examples/rails_test_adapters`: focused Haxe-authored Rails test fixture for
  default Minitest and explicit RSpec adapter output; the Rails runtime lane
  runs both outputs.
- `examples/rails_interop_app`: gradual Rails adoption with existing Ruby/ERB seams.
- `examples/shared_domain`: one validation and serialization module compiled
  to Ruby and JavaScript, with seven common vectors.
- `examples/todoapp_rails`: canonical RailsHx dogfood app with HHX, ActiveRecord, migrations, DeviseHx, Haxe-authored JS, Rails tests, production smoke, and Playwright.

## Operations And Release

- [RubyHx And RailsHx Production Readiness](railshx-production-readiness.md):
  stable `1.x` evidence, scope, and the cross-dimensional `1.0` approval bar.
- [RubyHx/RailsHx Public Contract](public-contract.md): federated 1.x API/ABI ownership, SemVer boundaries, deprecation, and public-release upgrade/rollback evidence.
- [Performance Viability](performance.md): representative compiler, generated
  startup, peak-memory, output-size, and gross-regression evidence without
  comparative speed claims.
- [Haxelib Packaging](haxelib-packaging.md): the consumer form of the
  Haxelib-compatible package.
- [Release Version Policy](release-version-policy.md): Conventional Commit version analysis, tag-derived lineage, the historical major-zero rules, and independent stable-major approvals.
- [Reproducible Release Artifacts](release-artifacts.md): tested-commit staging, canonical ZIP/gem bytes, full content manifests, SHA-256 sidecars, and consumer gates.
- [Tested-Commit Publication Workflow](release-publication-workflow.md): same-run release authorization, exact toolchain/action pins, minimal permissions, and trigger matrix.
- [Hosted Release Identity And Repair](release-hosting-and-repair.md): draft verification, exact hosted bytes, immutable releases/tags, and existing-tag-only recovery.
- [Live Release Protocol Evidence](release-live-evidence.md): stable `v1.0.0` publication, first protocol publication, tag/channel transition, exact artifact identities, immutable normal/repair proofs, and hosted no-release continuity.
- [DeviseHx Release Lane](railshx-devisehx-release-lane.md): incubated package metadata, CI gates, security/release checklist, and standalone split criteria.

## Contributors And History

### Plan And Reviews

- [Current Plan](plan.md): open epics in priority order, sequencing rules,
  lifecycle calendar, and how the plan relates to Beads. This is the only
  current plan.
- [Full Repository Review, 2026-11-29](reviews/2026-11-29-full-review.md):
  multi-agent review of correctness, Rails safety, performance, runtime, CI,
  and docs, with the finding register that seeded the plan.
- [RubyHx/RailsHx Stable 1.0 Readiness Review](reviews/rubyhx-railshx-1.0-readiness-review.md):
  exact-commit evidence, stable-major approval, bounded findings, support
  contract, and the path from independent review to `1.0`.
- [GPT 5.6 Pro 1.0 Review Packet](reviews/rubyhx-railshx-gpt56-1.0-review.md):
  independent repository, architecture, product, and stable-release audit brief.
- [Original Product Brief](reviews/original-product-brief.md): the planning
  conversation that started the project. It is history, not a description of
  what works today.

### Compiler And Testing

- [Repository Development](development.md): contributor gates, example/test
  ownership, hooks, bead workflow, inventory commands, and repository map.
- [Ruby Compiler Correctness](compiler-correctness.md): exhaustive typed-expression ownership and fail-closed diagnostics.
- [Ruby AST And Semantic Lowering](ruby-ast-and-semantic-lowering.md):
  structural Ruby syntax, validated callable/runtime plans, raw-site inventory,
  and contributor boundaries.
- [Testing Strategy And Agent Feedback Loops](testing-strategy.md): independent
  evidence axes, measured feedback rings, fast canary usage, stopping rules,
  current qualification gaps, and staged impact selection.
- [Change-Impact Test Recommendations](change-impact-test-selection.md): how
  a changed path selects its test commands.
- [Testing Scorecards](testing-scorecards.md): independent compiler, runtime,
  Ruby-native/package, upstream-provenance, and example/downstream claims.
- [Testing Strategy Convergence Review](reviews/testing-strategy-review-2026-08-01.md):
  behavior-first delta, red/oracle/tracer evidence, timings, and residual Beads.
- [Gem-Layer Testing](railshx-gem-layer-testing.md): testing pyramid for reusable RailsHx companion packages over Ruby gems.
- [Std Ownership](stdlib-ownership.md): how Ruby/Haxe std coverage is tracked.
- [Ruby Stdlib Parity Audit](ruby-stdlib-parity-audit.md): upstream Haxe std candidate accounting for Ruby.
- [Gap Report Guidance](gap-report-guidance.md): updating std/runtime coverage inventory.
- [RailsHx Component Dependency Audit](railshx-component-dependency-audit.md):
  the dependency closure of each supported RailsHx component slice.

### Design Records And Audits

These documents explain why a surface has its current shape. They are not the
plan. Use [Current Plan](plan.md) for what happens next.

- [RailsHx Roadmap](railshx-roadmap.md): historical Rails plan and
  sequencing, kept for rationale.
- [RailsHx Post-Core Roadmap](railshx-post-core-roadmap.md): historical plan
  for the surfaces after the CRUD core.
- [RubyCompiler Rails Module Extraction](ruby-compiler-rails-module-extraction.md):
  how the Rails code moved out of the root compiler file.
- [Generators And Tasks](railshx-generators-and-tasks-design.md): Rails-native generator/task ownership, generated starter skeleton, and `hxruby:start` workflows.
- [Query Expression Design](railshx-query-expression-design.md)
- [Projection And Grouping Design](railshx-projections-grouping-design.md)
- [Routing Design](railshx-routing-design.md)
- [Full-Stack Hotwire Design](railshx-full-stack-hotwire-design.md)
- [Haxe-Level Hotwire Layer](railshx-hotwire-haxe-layer-design.md): the Turbo, DOM and Hotwire packages, and the job of each.
- [View-Local Helpers](railshx-view-local-helpers-design.md): small pure helpers beside the HHX markup that uses them.
- [DSL Ergonomics Audit](railshx-dsl-ergonomics-audit.md): the authoring shape of each RailsHx DSL.
- [DeviseHx Design](railshx-devisehx-design.md): folded GPT 5.5 Pro review, API shape, extraction strategy, escape hatches, tests, and rollout plan.
- [DeviseHx GPT 5.5 Pro Prompt](reviews/railshx-devisehx-gpt55-prompt.md): historical,
  advisory design review packet for the Devise companion layer. It is a
  record of that review, not a required step.
- [Ruby Stdlib R&D Plan](ruby-stdlib-rd.md): staged typed stdlib coverage, runtime-helper policy, and follow-up beads.
- [Type Safety Review](railshx-type-safety-review.md)
- [Typed API Production Gap Audit](railshx-typed-api-production-gap-audit.md): current typed API gaps.

## Local Public-Readiness Checks

```bash
haxelib install formatter
brew install gitleaks
rake hooks:install
rake format:haxe:check
rake security:gitleaks
npm test
```

The pre-commit hook formats staged `.hx` files with `haxe-formatter` and runs staged gitleaks. CI runs a full formatter check, the compiler/Rails matrix, release-contract checks, and secret scanning.
