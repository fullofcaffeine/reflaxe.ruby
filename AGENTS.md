# Agent Instructions

Root guidance for `haxe.ruby`: RubyHx, a Haxe-to-Ruby compiler with its std and runtime, and RailsHx, the Rails layer built on it.

Nested AGENTS.md files hold subsystem rules; before changing files under a directory, read every AGENTS.md from the root down to that directory. The repository map below also names the nested files that apply across directories.

This project uses **bd** (beads) for issue tracking. Run `bd prime` for current workflow context, or `bd onboard` for the minimal setup snippet.

## Quick Reference

```bash
bd ready              # Find available work
bd show <id>          # View issue details
bd update <id> --status in_progress  # Claim work
bd close <id>         # Complete work
git push -u origin <branch>  # Share a work branch (never push main: see Landing Work)
```

The current plan is [`docs/plan.md`](docs/plan.md): it lists the open epics in
priority order, and Beads owns the detail. The latest full review and its
finding register are in
[`docs/reviews/2026-11-29-full-review.md`](docs/reviews/2026-11-29-full-review.md).

## Everyday Commands

```bash
npm run test:<owner>          # Smallest semantic-owner test for the change (R0)
npm run test:change-impact-explain -- --path <path>   # Which owners a path affects
npm run test:agent-smoke      # Fast repository canary (R1)
npm run test:snapshots        # Generated-code contract (primary codegen gate)
npm test                      # Full local matrix (long; CI runs it on every PR)
```

Compile one pure-Ruby fixture directory without npm (from the repo root):
`haxe -D ruby_output=OUT -D reflaxe_runtime -cp src -cp FIXTURE -cp vendor/reflaxe/src --macro "reflaxe.ruby.CompilerBootstrap.Start()" --macro "reflaxe.ruby.CompilerInit.Start()" -main Main`, then `ruby OUT/run.rb`.
Compare against the Haxe oracle with `haxe -main Main --interp` run inside the
fixture directory. An example that imports `ruby.*` also needs the std directory:
`haxe -cp ../../std -main Main --interp` from `examples/<name>`. See `docs/development.md` for the repository map and
`docs/testing-strategy.md` for feedback rings.

## Repository Map

| Path | Contents | Nested rules to read |
| --- | --- | --- |
| `src/reflaxe/ruby/` | Compiler orchestration, typed Ruby AST and lowering, naming, build context, Ruby/Rails compiler modules. | `src/reflaxe/ruby/AGENTS.md`; for `rails/**` and `macros/RailsInlineMarkup.hx` also `std/AGENTS.md`, `std/rails/AGENTS.md`. |
| `runtime/hxruby/` | `HXRuby` semantic helpers copied into generated output. | `src/reflaxe/ruby/AGENTS.md`. |
| `std/ruby/`, `std/reflaxe/` | Typed Ruby std and interop surfaces; `std/ruby/_std` holds upstream Haxe std overrides. | `std/AGENTS.md`; for `_std` shells also `src/reflaxe/ruby/AGENTS.md`. |
| `std/rails/` | Typed Rails authoring APIs, macros, and compiler-erased markers. | `std/AGENTS.md`, `std/rails/AGENTS.md`. |
| `std/devisehx/` | DeviseHx companion facades. | `std/AGENTS.md`, `std/rails/AGENTS.md`, `std/devisehx/AGENTS.md`. |
| `lib/` | The `hxruby` gem: Rails generators, adoption, Rake tasks, watcher, diagnostics. | `lib/AGENTS.md`; for generated app code also `std/AGENTS.md`, `std/rails/AGENTS.md`, `examples/AGENTS.md`. |
| `examples/` | Executable product and compiler contracts, including the canonical `todoapp_rails`. | `examples/AGENTS.md`, `std/AGENTS.md`, `std/rails/AGENTS.md`. |
| `examples/todoapp_rails/build/rails/` | Generated todoapp Rails output. `scripts/rails/todoapp.js` writes its `AGENTS.md`. | `examples/AGENTS.md`, then the generated `AGENTS.md`. |
| `scripts/ci/` | Snapshot, smoke, policy, generator, package, and release checks. | `scripts/ci/AGENTS.md`. |
| `scripts/rails/` | Rails helper scripts and the todoapp materializer. | `examples/AGENTS.md`, `lib/AGENTS.md`, `std/rails/AGENTS.md`. |
| `scripts/release/`, `.github/` | Release tooling and CI workflows. | This file: "Releases", "Landing Work". |
| `test/` | Snapshots, fixtures, and the change-impact ownership manifest. | This file: "Testing Strategy"; `scripts/ci/AGENTS.md`. |
| `docs/` | Guides, designs, audits, the plan, and reviews. | `docs/AGENTS.md`. |
| `vendor/`, `tools/`, `haxe_libraries/` | Pinned Reflaxe and Genes; Haxe-authored Ruby tools; package definitions. | This file; Genes client lane: `std/rails/AGENTS.md`; tools: `lib/AGENTS.md`. |

- Put durable guidance in the narrowest `AGENTS.md` that future agents will actually inherit. Rules that apply across the repository belong in the repo root, and compiler or RailsHx subsystem rules belong in that subsystem's nested `AGENTS.md` (see the repository map); generated RailsHx app workflow/style rules must also be emitted into the generated app's own `AGENTS.md`; subproject- or tool-specific guidance belongs in that subdirectory or upstream dependency docs when applicable. Before adding a rule, check whether it should live in root, `examples/**`, a generator template, Genes/client tooling docs, or a generated-app scaffold so the right future context sees it.

## Beads

`bd` (the version pinned in `.beads-toolchain`, 1.1.2 at the time of writing) is Dolt-backed locally; the ignored `.beads/embeddeddolt`/database files are the working store for CLI commands. This repo does not currently configure or require a Dolt remote. Instead, `bd` auto-exports issue state to the tracked `.beads/issues.jsonl`, and that JSONL file is the git-reviewed interchange artifact. Commit bead JSONL changes together with the code/docs they describe and share them through normal `git push`. Current `bd` versions do not provide a top-level `bd sync` command here; do not add it back. If local `bd` commands cannot see issues after a fresh clone or tool upgrade, hydrate the local ignored database from the tracked export with `bd bootstrap --yes` or `bd import .beads/issues.jsonl`.

The repo includes shared bd hook shims in `.beads-hooks/`. After cloning, run `bd hooks install --shared` once so git uses `core.hooksPath=.beads-hooks`; the hook shims run bd pre-commit/pre-push/post-merge/post-checkout logic and help keep the local Dolt store plus exported `.beads/issues.jsonl` aligned.

When the hooks first run after a bd/tooling upgrade, `.beads/issues.jsonl` may be normalized to bd's current JSONL shape, including `_type:"issue"` records. Treat that as a schema/export migration only after verifying the issue ID set and `bd ready`; do not assume tasks were lost just because the JSON shape or ordering changed.

## External Review Evidence

- Treat external, LLM, GPT, and "Oracle" reviews as evidence-backed hypotheses,
  not repository authority. Reproduce every material claim against the live
  tree, current canonical CI, hosted repository settings, published release
  bytes, and current primary upstream sources where the fact is time-sensitive.
- Preserve the distinction between what the reviewer inspected, what it actually
  executed, what canonical CI proved, and what remains inference or missing
  evidence. Do not turn an accepted dependency range, generated shape, passing
  snapshot, or prose claim into a broader support guarantee without the matching
  runtime or consumer evidence.
- Treat compatibility matrices as tested support and maintenance promises, not
  generated-code ceilings. Keep Ruby/Rails dependency ranges forward-permissive
  when the emitted artifacts are conventional, warn on unverified newer lines,
  and add a hard upper bound or version-specific branch only for a reproduced
  incompatibility with a focused test. Do not multiply the CI version cross-product
  without a concrete compatibility risk that the extra lane owns.
- Use reviews to discover and bound work, then refine, split, downgrade, reject,
  or extend findings when stronger repository evidence warrants it. Record
  corrections and newly discovered gaps in the owning review document and bead
  so later agents do not repeat the original assumption.
- Stable RailsHx support requires the complete dependency closure of every
  component slice the project markets as supported: required Haxe/std behavior,
  compiler lowering, `hxruby` helpers, direct `ruby.*` facades, Rails/gem APIs,
  generated artifacts, and target execution must have mandatory evidence. This
  is not a requirement to implement the whole Haxe or Ruby stdlib. If a missing
  dependency is required by a supported slice, implement and test it, narrow the
  slice, or fail closed; update `docs/railshx-component-dependency-audit.md` and
  its machine inventory whenever that closure changes.
- Use Oracle only for genuinely critical work when the problem or safe plan is
  unusually hard or materially undefined, competing paths are consequential,
  work no longer converges, or a critical plan/result needs a higher-quality
  independent challenge. Oracle may plan before implementation or review
  afterward; size and generic extra confidence alone are insufficient. Invoke
  the globally installed `oracle-review` skill (Claude Code: the Skill tool;
  Codex: `$oracle-review`) and let its caf-oracle facade own the ledger, agent
  provenance, checked evidence, browser dispatch, recovery, response capture,
  disposition, and archive. Do not maintain a parallel `/tmp/oracle` queue or
  manually upload and paste when the tool is available. If a show-me-your-work
  trail is active, link it to the caf-oracle request rather than duplicating
  artifacts. The evidence rules above still govern every finding.
- An Oracle or GPT Pro pass is advisory input, not a gate that only the owner
  can open. Do not write it into a bead's acceptance criteria unless the owner
  explicitly asks for that review; otherwise record the design decision and its
  evidence in the bead and proceed. Independent multi-agent reviews (for
  example several subagents on separate dimensions) follow the same evidence
  rules: reproduce material claims before filing them as confirmed.

## Ruby Profile Contract

The compiler has two public profile contracts: `ruby_first` and `portable`.

- `ruby_first` is the default Ruby-first contract: Ruby/Rails conventions win when they conflict with cross-target portability.
- `portable` is the Haxe-semantics-first contract: Haxe behavior wins when Ruby/Rails conventions would drift semantics.
- Both profiles should emit idiomatic Ruby whenever it is behavior-preserving.
- Treat profiles as semantic guardrails in one compiler pipeline, not separate backend engines.
- `idiomatic` is a compatibility alias for `ruby_first`; new docs, examples, and tests should prefer `ruby_first`.
- Do not introduce a public `metal` profile by analogy with `haxe.rust` or `haxe.go`; Ruby performance policy belongs in explicit optimizer/runtime defines unless a future profile has a real, tested, documented contract.
- Keep Rails apps `ruby_first` by default while allowing portable Haxe domain code to compile cleanly into idiomatic Ruby.

See `docs/profiles.md` before changing profile behavior.

## General Haxe->X Design Rule

- For any Haxe-to-target compiler or framework layer, target compatibility is the floor, not the Haxe API design ceiling. Target-shaped Haxe APIs are valid when they are intentional and help migration, interop, predictability, or a familiar framework mental model. They should still be typed, toolable, and improved by Haxe where practical. Canonical APIs should default to leveraging Haxe's strengths: types, macros, generated refs, properties, completion, and compile-time diagnostics. Keep 1:1 target facades available for interop and escape hatches, while preferring semantic wrappers when they improve readability or safety without changing target behavior.
- Prefer Haxe module-level functions/values when they fit the API and generated target shape. Do not introduce unnecessary shell classes just to host `public static` helpers when module-level declarations would be clearer, less verbose, and still type-safe/toolable. Keep nominal classes when the target artifact, metadata/macro contract, inheritance, type identity, framework convention, or generated output genuinely needs a class host.
- Avoid `Dynamic`, `Any`, broad `Reflect` access, and `cast` in new or changed Haxe code. Prefer generics, precise typedefs, abstracts, enums, externs, typed macro inputs, or narrow opaque wrappers that encode the boundary being crossed. Use these escape hatches only at explicit compiler/target interop seams where Haxe cannot model the target value directly; keep the unsafe operation local, document why it is necessary, state which operations are permitted, and prevent the unsafety from leaking into app-facing APIs or reusable std facades. Provenance-locked upstream fixtures may preserve upstream `Dynamic`/`cast` usage when the purpose is compatibility testing; do not normalize those fixtures into local style unless the fixture is explicitly adapted and documented.
- Do not introduce heterogeneous `Dynamic`/`Any` success-error tuples or bags merely to make native target exceptions catchable. Fix the target's exception lowering so native exceptions cross Haxe `try`/`catch` directly, or model a truthful typed extern/result contract when the data itself requires one. A generic helper such as `nativeValue<T>(result:Dynamic):T` is not considered a typed boundary because it asserts `T` without proving the native payload shape.
- For JSON-facing APIs, prefer the strongest practical typed model for the ownership boundary. If RailsHx/RubyHx owns or can infer the shape, use a precise typedef/enum plus parser/writer, generated codec, schema-derived contract, or macro-backed validator. If the JSON is deliberately open, prefer a recursive typed JSON value enum/abstract that limits operations over an opaque `Unknown` wrapper. Raw `ruby.Json`/`haxe.Json`, `Dynamic`, or `Unknown` are acceptable at explicit Rails/Ruby interop seams such as pass-through JSON columns, route/generator manifests, gem inventory blobs, external API payloads, or lossless storage/forwarding boundaries, but app-facing code should narrow or decode before reading fields. When `Unknown` remains, add a nearby comment explaining why a domain type, generated codec, schema contract, or typed JSON value was not practical; which operations are allowed (for example pass through, store, encode, compare identity, or immediately narrow); what prevents the unsafety from spreading into app APIs; and which owner, schema, fixture, or bead can replace it later. Do not name a broad `Unknown` wrapper as if it were a modeled domain value unless the wrapper documents and enforces that boundary contract.

The Haxe-facing API design rules for std facades and app code are in `std/AGENTS.md`.

## Product Direction

Rails work should follow the current plan in `docs/plan.md`. `docs/railshx-roadmap.md` and `docs/railshx-post-core-roadmap.md` are historical design context; use them for rationale, not for what to do next.

- Keep the product layering clear: `haxe.ruby`/RubyHx must remain a first-class pure Ruby compiler/runtime/interop target, and RailsHx is the first-class Rails layer built on top of it. Do not design APIs, docs, packaging, or examples as if Rails is the only consumer of generated Ruby. New Ruby framework layers should be able to reuse the compiler/std/runtime and add their own typed macros/generators either in this monorepo or in a separate repo that consumes `reflaxe.ruby`/`hxruby`.
- RubyHx must also remain useful as a typed Ruby authoring layer for developers who intentionally skip Haxe std abstractions and use lower-level Ruby-shaped APIs directly. Typed `ruby.*` facades, externs, native Ruby module/class contracts, and Ruby-first helper APIs are valid public surfaces when they preserve Ruby behavior and improve type-checking/tooling. Do not force every RubyHx use case through Haxe std wrappers; provide both Haxe-semantics std surfaces and typed Ruby interop surfaces with clear ownership boundaries.
- Treat RailsHx as the Rails-first layer on the existing Ruby compiler pipeline, not a separate backend.
- Treat production readiness as an explicit tracked contract, not an informal vibe. Any gap that blocks real production Rails adoption must be filed as a Bead under the matching open epic listed in `docs/plan.md` (the original `haxe.ruby-bjv` production-readiness epic is closed) and linked from `docs/railshx-production-readiness.md`; update that doc when adding, closing, or reclassifying production gates.
- Treat `examples/todoapp_rails` as the canonical RailsHx dogfood app and retroactive end-to-end compiler sentinel. It should be tested like a well-tested small Rails app: generated Rails model/unit tests for model behavior, controller/request tests for routing/params/render/redirect behavior, Rails integration/runtime gates for migrations/autoload/templates/assets, production smoke for deployable boot/precompile, and Playwright for user-visible browser/Turbo/importmap/Haxe-client behavior. When adding a canonical RailsHx compiler/framework feature, update the todoapp to exemplify it whenever it fits the app domain and would improve the example's teaching or regression value; also update the appropriate Rails-style test layer in the todoapp as part of the same task. Do not rely only on compiler smoke or snapshots.

## Cross-Cutting Design Rules

- Treat escape hatches as a production security surface. Before adding or widening raw Ruby, raw ERB, raw SQL/string fragments, unchecked template paths, app-facing `Dynamic`, or generator/LLM inference, update `docs/railshx-escape-hatch-security-audit.md`, add tests, and file/link the follow-up bead.
- Whatever can be generated or inferred by macros/generators should be generated or inferred. Do not make users repeat strings, paths, fields, module names, routes, params, or signatures when the compiler can derive them from typed Haxe metadata, Ruby/Rails source, schemas, routes, RBS/YARD, or checked filesystem state.
- Advanced Haxe features should not look like unexplained magic. When adding or changing macros, abstracts, abstract conversions (`@:to`/`@:from`), metadata-driven lowering, untyped/native escapes, or compiler-only helper types, add concise comments at the declaration or tricky branch explaining why the feature is used, how it works in Haxe, and what safety/UX boundary it enforces for RailsHx/RubyHx.
- Document modules and classes with a concise purpose/ownership/contract comment. For functions, add documentation once they pass a reasonable complexity threshold: non-obvious control flow, tricky target-language lowering, validation or safety boundaries, macro/compiler behavior, public API contracts, surprising side effects, or interactions with generated artifacts. Prefer comments that explain why the abstraction exists, what invariants it enforces, and how callers should use it; avoid restating the signature or narrating obvious statements. When a file intentionally stays tiny and self-evident, keep comments light, but public modules/classes should still say what role they play.
- Macros/generators that reference files or directories must fail closed by default: if a referenced path is missing or unsafe, raise a compile/generator error with a useful diagnostic. Only add unchecked escapes when the API name and docs make the risk explicit (`external`, `unchecked`, or similar), and prefer checked forms such as `Template.existing(...)` for normal app code.
- RailsHx must support explicit source-of-truth inversion per artifact group. For greenfield RailsHx code, Haxe/HHX should be the default source of truth and Rails/Ruby files are generated artifacts. For adoption/interop, Ruby/Rails files may deliberately remain the source of truth and Haxe consumes them through checked typed contracts, generated externs, or wrapper facades. Do not regenerate Rails-owned files; for partial ownership use manifest/header/marker blocks and fail closed on unowned content.
- Use `../haxe.compilerdev.reference` as a local reference source for Haxe/compiler internals, Haxe docs, Ruby, and Rails examples when those references are useful for implementation decisions.
- RailsHx-generated Rails artifacts need manifest/header-backed ownership as they harden. Generators and compiler output must refuse to overwrite existing Rails-owned Ruby, ERB, migration, route, or asset files unless the file is manifest-owned or the command uses an explicit documented force/repair path.
- Do not introduce raw app-level `__ruby__` to paper over missing Rails APIs; add typed `std/rails/**` or runtime wrappers instead.

## Releases

- Public GitHub releases must include semantic-release-style change notes: version heading, compare link, categorized change bullets, and commit links. Do not publish manual beta releases with only prose summaries; if a tag was recreated or an earlier public tag was retired, use the previous public baseline commit as the compare start and still list the concrete changes.
- RubyHx uses normal releases from `main`; stable major 1 is explicitly approved, while historical `v0.1.0-beta.2` does not create an ongoing beta channel. Version analysis must use the tested policy wrapper over the official Conventional Commit analyzer and derive lineage only from exact canonical `v<SemVer>` tags. The one-time historical transition may derive an ephemeral local `v0.0.0` alias only from the exact newest merged `v0.1.0-beta.2` tag; it must emit stable `v0.1.0`, keep compare notes anchored to the real beta tag, delete the alias before any push, prove remotely that the alias was never published, and become a no-op once stable lineage exists. Historical breaking changes during major zero advanced the minor until stable major 1 was independently approved; every later stable major requires its own contiguous `approvedStableMajors` approval and regression evidence. Missing/mismatched tags, invalid or unsupported SemVer, unknown majors, and unapproved stable breaking changes must fail closed; tracked package/gem/prose metadata must not seed the lineage.
- Tracked version surfaces use the intentional `0.0.0` development sentinel. Release preparation must inject version/tag/tested-SHA identity only into temporary Haxelib/gem staging, leave tracked files byte-identical, never rewrite or commit `CHANGELOG.md`/README/package metadata, and upload only fixed exact local artifact paths rather than globs. Build both artifacts solely from the tested Git tree; normalize canonical bytes; reject unsafe paths, links, modes, missing, altered, duplicate, or extra content through the embedded full manifest; and upload exact SHA-256 identity sidecars with the fixed ZIP and gem. GitHub Releases is the sole distribution host until a separately tested registry lane exists: do not claim that the ZIP is on the Haxelib registry or the gem is on RubyGems.org, and document consumer sidecar verification for both.
- Normal publication must be the final contents-write-only job of the same successful canonical-main push workflow, need every security/compiler/Rails/browser/production/release-contract lane, check out `github.sha` with full history, rebuild rather than import executable artifacts/caches, use only full-SHA Actions and exact reviewed runner/Node/npm/Ruby/RubyGems/Haxe/release-tool pins, and keep npm audit clean. Normal CI has no manual publication bypass; existing-tag repair must be manual, non-version-deriving, and share the fixed `release-${{ github.repository }}` concurrency group. Keep the live source/tag/artifact/workflow/immutability and no-release evidence in `docs/release-live-evidence.md`. See `docs/release-version-policy.md`, `docs/release-artifacts.md`, `docs/release-publication-workflow.md`, and `docs/release-hosting-and-repair.md`.
- Hosted releases must follow `docs/release-hosting-and-repair.md`: build and inspect both local artifacts before tag creation; upload only to a draft; bind HEAD, local/origin tag, Release tag, embedded ZIP/gem metadata, exact asset names/labels/sizes/digests, and downloaded bytes to one version/SHA; then publish and require native immutability. Unexpected custom assets fail. Existing-tag repair is manual and may create/resume a draft or replace only mismatched expected draft assets, but it must never run version analysis, check out main, persist Git push credentials, create/move/delete a tag, or mutate a completed release. Protect `refs/tags/v*` from deletion/non-fast-forward updates. In a multi-writer repository, restrict version-tag creation to a dedicated GitHub App ruleset bypass rather than a broad human/admin bypass.

## Testing Strategy

- Snapshot tests are the primary compiler/codegen contract. For RailsHx and RubyHx surfaces, prefer committed snapshots that show the exact generated Ruby, ERB, JS, migrations, initializers, and package-relevant artifacts users will review and run. If a change affects output shape or idiom, add/update snapshots first.
- Smoke tests are supporting contract tests, not a replacement for snapshots. Use them for targeted invariants: required files exist, key output snippets remain present, generated Ruby syntax-checks, invalid Haxe fixtures fail with useful diagnostics, strict-boundary rules hold, and package/generator commands produce expected structure.
- Rails runtime tests should stay thin and seam-focused. Use them only where Rails must consume generated artifacts: Zeitwerk/autoload paths, Rails boot/load order, ERB render locations and locals, migrations, route/request wiring, ActionMailer delivery/template lookup, ActiveStorage service/table integration, ActionCable channel test harness, importmap/assets, and production boot checks. Do not write broad tests that retest Rails behavior unless RailsHx adds custom runtime logic.
- Keep the testing pyramid aligned with `../haxe.elixir.codex`: snapshots first for compiler output, negative compile tests for type-safety boundaries, smoke tests for focused invariants, and runtime/browser/dogfood gates for target-framework consumption seams.
- Scale performance evidence to the product claims being made. Prefer a few representative, repeatable viability workloads with machine-readable results and broad runaway-regression caps; do not build a benchmark service, a noisy version cross-product, or tight hosted-runner timing gates without a concrete performance promise that needs them. Existing runtime/browser/production lanes continue to own behavioral correctness, and comparative speed claims require their own purpose-built evidence.
- Agents may start Docker when a check needs it, for example `npm run test:migration-databases` with PostgreSQL and MySQL. Clean up afterwards: give each container a clear name and start it with `--rm`, bind its ports to 127.0.0.1, and stop only containers that you started. Remove only images and volumes that you added. Never touch a container, volume, or image that existed before. Quit Docker Desktop only if you started it and nothing else uses it.
- If CI is failing, fix the failing checks before continuing feature work or starting another slice. Do not treat known-red CI as background noise; reproduce the relevant failing gate locally when practical, address the failure, and only continue once the repo is back to a passing state or the remaining external blocker is explicitly documented. GitHub Actions on the pushed branch must be green before considering a slice complete; after pushing, check the relevant workflow run status and follow up immediately on failures or pending checks instead of assuming local gates are enough.

Smoke-test and snapshot-coverage rules for the CI scripts are in `scripts/ci/AGENTS.md`.

## Landing Work (Session Completion)

**The owner authorizes agents to merge reviewed PRs and release through
normal CI without asking again.** Always use a branch and pull request. Never
push directly to `main`. Only the owner can lift an explicit hold or decide
reserved questions such as licensing and approval of a new stable major.
Respect draft, review-only and stop instructions.

Each merge can publish a release. The `release` job in `.github/workflows/ci.yml`
publishes from green `main` when the commits warrant it. Follow the Releases
rules above. This authorization does not change the release or repair process.

When ending a work session:

1. **File issues for remaining work** as Beads under the matching epic in
   `docs/plan.md`.
2. **Run quality gates** if code changed: the semantic-owner tests, then the
   canary or snapshots as the change widens (see Everyday Commands).
3. **Record progress** on the owning Beads issue. Keep it open through landing.
4. **Push the work branch and open or update its pull request**:
   ```bash
   git switch -c <type>/<short-name>   # if still on main
   git push -u origin <branch>
   gh pr create --base main            # or update the existing PR
   ```
5. **Review and merge** the PR you own once independent review covers the
   current head, feedback is resolved, CI is green and all required approvals
   are in place. Verify the head again at merge time. If it changed, recheck
   review and CI. Never use an admin override or bypass protections.
6. **Verify landing** on `main`. Follow that commit's CI through the release
   job. Verify any published release against the tested commit and its
   artifacts, or confirm that the workflow found no release due. Fix failures
   or record the blocker, owner and next action on the issue.
7. **Reconcile and hand off**. Close completed issues with evidence. Record
   remaining work on shared issues. Clean up only your own branches and
   worktrees after checking for unique work. Report what landed and what
   remains.

Rules:
- Commit and push the branch after each coherent slice; do not accumulate
  several finished slices locally.
- Do not leave finished work only on a local branch. If a push fails, fix the
  cause and retry.
- Parallel agents in separate worktrees share one Beads database through the
  git hooks. Do not bypass the hooks. Instead, one coordinating agent owns all
  Beads writes and all commits. Worker agents stage their finished changes
  and hand over proposed commit messages; the coordinator commits each slice
  with the hooks enabled and commits the exported `.beads/issues.jsonl` on
  one branch only.
