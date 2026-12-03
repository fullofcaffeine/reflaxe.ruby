# RubyHx And RailsHx Plan

This is the single current plan. It lists the open epics in the order they
should be worked and explains why. Beads (`bd`) own the detail: status,
assignees, acceptance, dependencies, and evidence. This file lists only epic
IDs and the few child IDs needed to explain sequencing. When the order or
scope changes, update this file in the same change that updates the epics.

Last revised 2026-12-01, after the review pull requests merged. The reasons are
in the [full repository review](reviews/2026-11-29-full-review.md).

## Where The Project Stands

RubyHx and RailsHx are stable `1.x` (latest release `v1.25.3`). The shipped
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
- **CI health.** `main` could not pass its own security lane until #55.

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

On 2026-11-30 the review pull requests merged as one linear stack, in this
order: #55 advisories, #57 compiler performance, #58 hermetic CI scripts, #59
Rails literal escaping, #62 differential lane, #63 linear runtime strings, #60
core wrong-code fixes, #61 null-safe String concatenation, and #56 this plan.
Each one had an independent review first. The findings are in the register's
pre-merge section, and the ones not fixed on the branches are beads.

Still in flight:

| Epic | Work in flight | Beads |
| --- | --- | --- |
| Migration adoption `haxe_ruby-w7fn` | `zsf.6` dry-run (branch `feat/migration-adoption-dry-run`), in review | `zsf.6` |

## Next

In priority order. Pick the first epic with ready beads unless a P0 bug arrives.

1. **Compiler correctness `haxe_ruby-jlqg` (P0).** The differential lane is a
   release gate (#62). Fix the remaining P0 classes in this order:
   - closures in loops (`jlqg.2`);
   - `haxe.Exception` (`jlqg.6`);
   - name collisions and reserved members (`jlqg.9`);
   - static init and require order (`jlqg.12`);
   - Rails-mode std references (`jlqg.13`);
   - optional arguments (`jlqg.8`);
   - the follow-ups from the pre-merge review: a null anonymous-structure write
     that no longer raises (`jlqg.24`, a regression from #60) and a postfix
     increment as a switch-branch value (`jlqg.25`);
   - small wrong-result bugs that fit between the classes above: `Sys.print`
     and `Sys.exit` lowerings inside a user method of the same name (`jlqg.22`),
     regex anchors that match at every line (`jlqg.23`), and `Sys.systemName`
     (the rest of `d4ue.2`).

   Then make the three contract decisions: string index unit (`jlqg.16`), the
   static flag (`jlqg.18`), and the portable formatting contract (`jlqg.19`).
2. **RailsHx artifact safety `haxe_ruby-fj0j` (P0).** Add ownership checks at the
   output boundary (`fj0j.4`) and name or close the unescaped sinks
   (`fj0j.5`). Then remove `Dynamic` from app-facing std (`fj0j.8`).
3. **CI and dependency health `haxe_ruby-99t1` (P0-P2).** Replace literal pins
   with shape checks (`99t1.2`), group Dependabot (`99t1.3`), support json 3
   (`99t1.11`), then shard CI (`99t1.8`) and turn the large smokes into fixtures
   (`99t1.9`).
4. **Toolchain lifecycle 2027 `haxe_ruby-9rea` (P1, dated).** The browser and
   production lanes run on Ruby 3.4 (`9rea.1`) and a Node 24 compatibility lane
   exists (`9rea.2`). Two dated retirements remain: remove Ruby 3.3 by
   2027-03-31, and move the release toolchain to Node 24 and remove Node 22 by
   2027-04-30. These calendar gates fail CI on their own; schedule both no later
   than February 2027. The steps are in
   [Compatibility Matrix](compatibility-matrix.md#lifecycle-retirement).
5. **Compiler performance `haxe_ruby-o91i` (P1).** Warm-server correctness
   (`o91i.2`), then the watcher server lane (`o91i.3`) and stage attribution
   (`o91i.5`).
6. **Runtime and std `haxe_ruby-d4ue` (P1-P2).** The std gaps from the #63
   review (`d4ue.5`): `Bytes.ofString` keeps characters instead of UTF-8 bytes,
   so Base64 and Md5 are wrong for non-ASCII text, and `haxe.Serializer` fails.
   Then non-ASCII indexing (`d4ue.3`, after the index-unit decision) and
   hot-path scaffolding (`d4ue.4`).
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
| 2027-03-31 | Ruby 3.3 sunset in `lib/hxruby/support_matrix.json`; remove it from the matrix | `haxe_ruby-9rea.1` |
| 2027-04-30 | Node 22 end of life; move the release toolchain to Node 24 first | `haxe_ruby-9rea.2` |
| 2028-04-30 | Node 24 end of life | none yet |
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
