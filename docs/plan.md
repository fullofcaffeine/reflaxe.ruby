# RubyHx And RailsHx Plan

This is the single current plan. It lists the open epics in the order they
should be worked and explains why. Beads (`bd`) own the detail: status,
assignees, acceptance, dependencies, and evidence. This file lists only epic
IDs and the few child IDs needed to explain sequencing. When the order or
scope changes, update this file in the same change that updates the epics.

Last revised 2026-11-29, after the
[full repository review](reviews/2026-11-29-full-review.md).

## Where The Project Stands

RubyHx and RailsHx are stable `1.x` (latest release `v1.25.1`). The shipped
surface is described in the guides indexed by [docs/README.md](README.md):
typed Ruby interop and std facades, the two profiles, typed ActiveRecord and
relations, controllers and strong params, HHX templates, mailers, jobs,
storage, Turbo and ActionCable, the routes DSL, generators and adoption tools,
Haxe-authored tests, the canonical todo app, and reproducible GitHub releases.

The 2026-11-29 review changed the priorities. Breadth is not the bottleneck.
These are:

- **Correctness of everyday Haxe code.** Differential testing found more than a
  dozen wrong-code bugs in basic constructs (closures in loops, do-while,
  function-typed fields, anonymous-structure writes, null concatenation,
  `haxe.Exception`, increments, static init order).
- **Safety of emitted Rails artifacts.** String literals become live Ruby
  interpolation, and Rails-owned files can be overwritten.
- **CI health.** `main` could not pass its own security lane.

Breadth work waits until those are under control.

## Sequencing Rules

1. CI on `main` must be green before other work lands (AGENTS.md).
2. Correctness and safety before performance; performance before breadth.
3. A performance change is either byte-identical in generated output (prove it
   with `diff -r` and snapshots) or measured against a stated workload.
4. Every wrong-code fix lands with a differential fixture once the differential
   lane exists, and shrinks its known-differences list.
5. Changes to the default generated shape (namespace, shells, scaffolding)
   ship behind a define first and become default only at a major release.

## Now

In flight as of 2026-11-29. Each item is a branch and pull request; merging is
the owner's decision.

| Epic | Work in flight | Beads |
| --- | --- | --- |
| CI and dependency health `haxe_ruby-99t1` | PR #55: npm and Ruby advisories; CI de-duplication and a hermetic compile helper | `99t1.1`, `99t1.4`-`.7` |
| Compiler correctness `haxe_ruby-jlqg` | Differential lane; fixes for do-while, function-typed fields, anonymous writes, null concatenation, increments, TMeta statements, `htmlEscape` temps | `jlqg.1`, `.3`-`.5`, `.7`, `.10`, `.11`, `.14` |
| RailsHx artifact safety `haxe_ruby-fj0j` | One literal escaper for Ruby, ERB, and HTML attributes; reject dropped template statements | `fj0j.1`-`.3` |
| Compiler performance `haxe_ruby-o91i` | Memoized type data, no exponential String lowering | `o91i.1` |
| Runtime and std `haxe_ruby-d4ue` | Linear string helpers, StringBuf, EReg; std helper fixes | `d4ue.1`, `d4ue.2` |
| Docs and guidance `haxe_ruby-z3lb` | This plan, the review register, safe landing rules, repo `CLAUDE.md` | `z3lb.1`, `.2`, `.7` |
| Migration adoption `haxe_ruby-w7fn` | `zsf.6` dry-run (branch `feat/migration-adoption-dry-run`), two small fixes before landing | `zsf.6` |

Open pull requests, in the merge order that keeps every lane green (each one
is stacked on the one before it where noted):

1. #55 advisories (base for everything else).
2. #57 compiler performance, #58 CI speed and hermetic compiles, #59 Rails
   literal escaping: each stacked on #55 only.
3. #62 differential lane (stacked on #55), then #63 runtime strings and #60
   core wrong-code fixes (each stacked on #62), then #61 null concatenation
   (stacked on #60; needs the owner's decision first).
4. #56 this plan.

Each fix PR removes the known-differences entries it resolves. If two of them
merge in a different order, rebase the later one and rerun
`npm run test:differential`.

## Next

In priority order. Pick the first epic with ready beads unless a P0 bug arrives.

1. **Compiler correctness `haxe_ruby-jlqg` (P0).** Make the differential lane
   required in CI. Then fix the remaining P0 classes in this order:
   - closures in loops (`jlqg.2`);
   - `haxe.Exception` (`jlqg.6`);
   - name collisions and reserved members (`jlqg.9`);
   - static init and require order (`jlqg.12`);
   - Rails-mode std references (`jlqg.13`);
   - optional arguments (`jlqg.8`).

   Then make the three contract decisions: string index unit (`jlqg.16`), the
   static flag (`jlqg.18`), and the portable formatting contract (`jlqg.19`).
2. **RailsHx artifact safety `haxe_ruby-fj0j` (P0).** Add ownership checks at the
   output boundary (`fj0j.4`) and name or close the unescaped sinks
   (`fj0j.5`). Then relax the prism pin (`fj0j.7`) and remove `Dynamic` from
   app-facing std (`fj0j.8`).
3. **CI and dependency health `haxe_ruby-99t1` (P0-P2).** Replace literal pins
   with shape checks (`99t1.2`), group Dependabot (`99t1.3`), support json 3
   (`99t1.11`), then shard CI (`99t1.8`) and turn the large smokes into fixtures
   (`99t1.9`).
4. **Toolchain lifecycle 2027 `haxe_ruby-9rea` (P1, dated).** Move the browser
   and production lanes off Ruby 3.3 before 2027-03-31 and add Node 24 before
   2027-04-30. These calendar gates fail CI on their own; schedule them no later
   than February 2027.
5. **Compiler performance `haxe_ruby-o91i` (P1).** Warm-server correctness
   (`o91i.2`), then the watcher server lane (`o91i.3`) and stage attribution
   (`o91i.5`).
6. **Runtime and std `haxe_ruby-d4ue` (P1-P2).** Non-ASCII indexing (`d4ue.3`,
   after the index-unit decision) and hot-path scaffolding (`d4ue.4`).
7. **Generated Ruby shape `haxe_ruby-xq5l` (P1).** Stop reopening core `Math`
   (`xq5l.2`). Add the namespace root and usage-gated shells behind a define
   (`xq5l.1`).
8. **Migration adoption `haxe_ruby-w7fn` (P1).** Continue `zsf.7` to `zsf.10` in
   their dependency order.
9. **Docs and guidance `haxe_ruby-z3lb` (P2).** Slim `AGENTS.md` into nested
   files together with the prose-pin reduction (`z3lb.3`, `z3lb.4`), then the
   archive and index work.
10. **Compiler decomposition `haxe_ruby-0yfx` (P2).** Extract by coupling,
    starting with migrations and routes (`0yfx.1`). Then AST declaration nodes
    and the special-call dispatch table.

## Later

- **RailsHx breadth `haxe_ruby-5ef1` (P3).** I18n, caching, JSON API rendering,
  nested attributes, Haxe-position stack traces, the deferred mailer, storage,
  Turbo and engine follow-ups, and the Genes upgrade.
- **Shared warm server in CI** (`o91i.4`), after warm-server correctness.

## Lifecycle Calendar

| Date | Event | Owner bead |
| --- | --- | --- |
| 2027-03-31 | Ruby 3.3 sunset in `lib/hxruby/support_matrix.json` | `haxe_ruby-9rea.1` |
| 2027-04-30 | Node 22 end of life | `haxe_ruby-9rea.2` |
| 2027-10-10 | Rails 8.1 security support ends | `haxe_ruby-9rea.3` |

## Non-Goals

- A public `metal` profile (see AGENTS.md "Ruby Profile Contract").
- A transform-pass registry or fact-gated pass skipping modelled on
  haxe.elixir.codex. Ruby lowering is single-pass, so there is nothing to gate.
- Benchmark services or tight hosted-runner timing gates (see
  `docs/performance.md`).
- Replacing Rails-owned runtime tasks such as `db:migrate` or `bin/rails test`.

## How This Plan And Beads Relate

- Every "Next" or "Later" line names an epic ID. New work becomes a child bead
  of the matching epic; if no epic fits, add one here first.
- A document that defers work must name the bead that tracks it.
- Historical plans remain for rationale only:
  [railshx-roadmap.md](railshx-roadmap.md) and
  [railshx-post-core-roadmap.md](railshx-post-core-roadmap.md).
