# RubyHx And RailsHx Plan

This is the single current plan. It lists the open epics in the order they
should be worked and explains why. Beads (`bd`) own the detail: status,
assignees, acceptance, dependencies, and evidence. This file lists only epic
IDs and the few child IDs needed to explain sequencing. When the order or
scope changes, update this file in the same change that updates the epics.

Last revised 2026-12-04, after the correctness backlog cleared and the owner set
three new product goals. The earlier reasons are in the
[full repository review](reviews/2026-11-29-full-review.md).

## Where The Project Stands

RubyHx and RailsHx are stable `1.x`. A release ships from every green `main`
push whose commits warrant one; see
[GitHub Releases](https://github.com/fullofcaffeine/reflaxe.ruby/releases)
for the current version. The shipped surface is described in the guides indexed
by [docs/README.md](README.md), and the product case is in
[Why RubyHx](why-rubyhx.md).

The 2026-11-29 review made correctness of everyday Haxe code, safety of emitted
Rails artifacts, and CI health the bottlenecks. Since then:

- **Correctness.** The differential lane compares Ruby output with
  `haxe --interp`. Its known-bug list went from 82 entries to none; what
  remains is documented intentional differences (`test/differential/known-differences.json`).
  Wrong-code reports still arrive from audits and stay P0/P1 in `jlqg`.
- **Emitted-artifact safety.** Literal escaping, output ownership and
  containment, and the HHX URL, style, script and asset sinks fail closed.
  Remaining `fj0j` items are narrower holes and diagnostics.
- **CI.** `main` is green. Hosted runner capacity, not test failures, is the
  current limit on throughput.

On 2026-12-03 the owner set three product goals that now shape the order below:

1. **A better way to write Ruby and Rails.** The docs must show, with real
   compile errors, where a typed compile-time layer beats plain Rails, and be
   honest about costs (done in the README and `why-rubyhx` rewrite; follow-ups
   in `z3lb`).
2. **Examples that are sound, current, and show the benefit.** An audit of all
   32 examples found stale framing, real todoapp bugs (unsafe migrations, a
   cascade that deleted rows during a SQLite rebuild), and type holes the
   comments overclaimed.
3. **A fast compiler that is not a dev-loop bottleneck.** Measured: about 10 s
   for a cold todoapp compile, mostly Haxe typing the compiler itself, and about
   2 s warm through `haxe --wait`. Target, on a quiet machine: about 1 s from
   save to Ruby with the managed server, about 5 s cold.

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

Pull requests in flight on 2026-12-04 (each with its bead; merge as CI turns
green). Already merged that day: the README and `why-rubyhx` rewrite (#104),
the examples index and headers (#106, `z3lb.11`), and the managed compile
server in the dev watchers (#107, `o91i.3`).

| Area | Work | Beads |
| --- | --- | --- |
| Rails mode | erased class values warn in 1.x; typed requires and static init under Zeitwerk | `jlqg.45`, `jlqg.43` |
| Examples | todoapp migrations safe on populated data; model and docs true | `jlqg.72`, `5ef1.21` (part) |
| Speed | Rails std types on demand; generation hot spots | `o91i.10`, `o91i.7` |
| Types | `Template.of(View)` carries the view's locals type | `jlqg.64` |
| Diagnostics | model metadata errors positioned; cross-model association checks | `jlqg.65`, `jlqg.66` |

## Next

In priority order. Pick the first epic with ready beads unless a P0 bug arrives.

1. **Compiler correctness `haxe_ruby-jlqg` (P0).** New wrong-code and type-hole
   reports first: `ruby.Symbol` accepts a String (`jlqg.71`), models drop static
   variables (`jlqg.68`), static-init cycles (`jlqg.69`), erased classes in
   runtime positions (`jlqg.70`). Keep the differential known-bug list at zero.
2. **Compiler speed `haxe_ruby-o91i` (P1, owner goal).** After the two speed
   pull requests: require collection without `trackUsedTypes` and memoized
   type identity (`o91i.11`), the cold typing cost of `RubyCompiler.hx` and
   keeping Rails lowering out of pure-Ruby builds (`o91i.12`), managed-server
   follow-ups (`o91i.13`), remaining hot spots (`o91i.14`), the stage benchmark
   with warm workloads and counters (`o91i.5`), and build macros that return
   early (`o91i.6`). Guard regressions with counters and broad caps, not tight
   timing gates.
3. **Examples and docs `haxe_ruby-z3lb` (P1-P2, owner goal).** Language tour
   rewrites and a null-safety example (`z3lb.12`), merge the overlapping
   interop examples (`z3lb.13`), example test hygiene (`z3lb.14`), follow-ups
   (`z3lb.15`), app-author onboarding (`z3lb.9`), a diagnostic catalogue with a
   doc check (`z3lb.10`). The licence of generated output and the copied
   runtime needs an owner decision (`z3lb.8`, P1).
4. **RailsHx artifact safety `haxe_ruby-fj0j` (P0-P2).** Cross-model form
   fields (`fj0j.32`), migration names that operations define (`fj0j.33`),
   cascade plus SQLite rebuild (`fj0j.34`), `Dynamic` in app-facing std
   (`fj0j.8`), template statements and URL residuals (`fj0j.13`, `fj0j.29`,
   `fj0j.30`).
5. **RailsHx authoring quality `haxe_ruby-5ef1` (P2).** Diagnostics an agent
   can act on: Rails hints on raw type errors (`5ef1.15`), JSON diagnostics and
   codes (`5ef1.16`), generated-app `CLAUDE.md` and error guide (`5ef1.17`).
   Then enum-backed columns (`5ef1.18`), typed association traversal
   (`5ef1.22`), the ceremony pass (`5ef1.19`), the todoapp validation UX
   (`5ef1.21`), browser source maps (`5ef1.14`), and the example code
   freshness items (`5ef1.20`, `5ef1.23`-`5ef1.27`).
6. **Generated Ruby shape `haxe_ruby-xq5l` (P1-P2).** Namespace root and
   usage-gated shells behind a define (`xq5l.1`), Rails-mode output shape
   (`xq5l.9`), enum switch lowering (`xq5l.10`), cosmetic shape (`xq5l.11`),
   reflection metadata only when reachable (`xq5l.3`).
7. **CI and dependency health `haxe_ruby-99t1` (P2).** json 3 (`99t1.11`),
   CI sharding (`99t1.8`), table-driven smokes (`99t1.9`), shared-domain and
   production browser coverage (`99t1.15`).
8. **Toolchain lifecycle 2027 `haxe_ruby-9rea` (P1, dated).** Remove Ruby 3.3
   by 2027-03-31 and move the release toolchain to Node 24 before 2027-04-30;
   schedule both no later than February 2027. Qualify the next Rails line
   (`9rea.3`).
9. **Runtime and std `haxe_ruby-d4ue` (P2).** Non-ASCII indexing (`d4ue.3`),
   hot-path scaffolding (`d4ue.4`), typed typedef reads (`d4ue.7`).
10. **Migration adoption `haxe_ruby-w7fn` (P2).** `zsf.8` to `zsf.10` in
    dependency order.
11. **Compiler decomposition `haxe_ruby-0yfx` (P2).** Extract by coupling,
    starting with migrations and routes (`0yfx.1`); it also serves `o91i.12`.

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
