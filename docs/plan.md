# RubyHx And RailsHx Plan

This is the single current plan. It lists the open epics in the order they
should be worked and explains why. Beads (`bd`) own the detail: status,
assignees, acceptance, dependencies, and evidence. This file lists only epic
IDs and the few child IDs needed to explain sequencing. When the order or
scope changes, update this file in the same change that updates the epics.

Last revised 2026-12-22, after v1.43.3: 94 beads closed since 2026-12-09
(v1.33.0), CI runs as shards, and every remaining item in the correctness
epic is P3. The earlier reasons are in the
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
  Wrong-code reports still arrive from audits and stay P0/P1 in `jlqg`. Since
  2026-12-09, 26 `jlqg` beads closed, among them used-value pushes
  (`jlqg.86`), String `toString` and core method values (`jlqg.89`,
  `jlqg.90`), and null String and Array receivers (`jlqg.91` to `jlqg.93`).
- **Emitted-artifact safety.** Literal escaping, output ownership and
  containment, and the HHX URL, style, script and asset sinks fail closed.
  Private methods and instance variables of controllers, mailers and channels
  are no longer public Rails actions (`fj0j.41`, `fj0j.43`). Remaining `fj0j`
  items are P3: narrower holes and diagnostics.
- **CI.** `main` is green. Since #212 the `npm test` lanes run as seven shard
  legs (`scripts/ci/test-shards.json`): lanes that run Ruby on Ruby 3.3, 3.4
  and 4.0, lanes that only compile or compare once on Ruby 3.4. The slowest
  leg took 9.4 minutes on its first hosted run, down from 16 to 24. Each slice
  lands through its own pull request once its CI is green.
- **Adoption.** A real trial on 2026-12-04 could not add RailsHx to a default
  Rails 8.1 app from the release files. Since v1.28.2, `hxruby:install`
  completes in an existing app without replacing Rails-owned files, both
  targets build from the release ZIP and gem with plain Haxe or lix, and
  [the existing-app guide](add-railshx-to-an-existing-app.md) quotes real
  output. Rails-owned migrations can move to Haxe ownership with a
  digest-bound journal, and the compiler stops on drift instead of
  overwriting them (`zsf.8`, `w7fn.2`, `w7fn.3`).
- **Compiler size.** `RubyCompiler.hx` went from 14,485 to 8,766 lines as
  migrations, routes, declarations, the controller lifecycle, Rails tests,
  mailer lifecycle and action visibility moved to their own modules. The
  ceilings in `scripts/ci/ruby-compiler-decomposition-check.js` only go down.
- **Compile speed.** The slow typing came from Haxe 4.3.7 string interpolation
  deep in large files (#127). Cold hello world went from 1.68 to 0.71 s of
  CPU, the todoapp from 2.76 to about 1.5 s, and a warm todoapp compile is
  about 0.47 s (#132), and `o91i.19` later cut about 27 percent of the
  CPU time of that compile. The todoapp watchers rebuild only the target an edit
  affects (#180). `docs/performance.md` has the numbers and the rules.
- **Runtime test lanes.** Seven Rails runtime lanes never ran a test until #128
  (v1.30.2): their apps had no `bin/rails`. Every lane now proves each declared
  test ran. The first real runs found and fixed bugs in mail templates, the
  mailer generator, runtime `Status` values, channel tests, support-class
  requires (#130) and `DeserializationError` (#133).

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

Landed from 2026-12-09 to 2026-12-22 in v1.33.0 to v1.43.3 (beads closed
after green main CI). The larger changes: namespaced Rails apps (`5ef1.8`,
`5ef1.9`), migration ownership transfer and its drift stop (`zsf.8`,
`w7fn.2`, `w7fn.3`), private Rails artifact members kept out of actions
(`fj0j.41`, `fj0j.43`), `Dynamic` removed from app-facing RailsHx std
(`fj0j.8`, `fj0j.39`), opt-in pruning of reflection metadata and one runtime
per output (`xq5l.3`, `xq5l.7`), typed mailer lifecycle and Rails test
helpers (`5ef1.49`, `5ef1.48`), the special-call dispatch table and
declaration AST nodes (`0yfx.3`, `0yfx.2`), the AGENTS.md split (`z3lb.3`),
the correctness fixes listed above, and CI shards (`99t1.8`).

In flight (each with its bead; merge as CI turns green):

| Area | Work | Beads |
| --- | --- | --- |
| Correctness | Erased classes in runtime positions; null String padding and compare | `jlqg.70`, `jlqg.94` |
| Docs | This plan refresh | `z3lb.7` |

## Next

In priority order. Pick the first epic with ready beads unless a P0 bug arrives.

1. **Compiler correctness `haxe_ruby-jlqg` (P0 epic).** New wrong-code reports
   first, and keep the differential known-bug list at zero. Every open item is
   P3. After the in-flight pair: static-init cycles and their dependency
   search (`jlqg.69`, `jlqg.44`), runtime requires for the remaining output
   kinds (`jlqg.76`), then the reflection and Dynamic-call gaps (`jlqg.39`,
   `jlqg.55`, `jlqg.60`).
2. **Compiler speed `haxe_ruby-o91i` (P1, owner goal).** Typing is no longer
   the bottleneck, and the warm rebuild hotspots are done (`o91i.19`; see
   Stage Attribution in `docs/performance.md`). Next: the managed-server
   follow-ups (`o91i.13`: a lane for the Node watch path, cleanup after a killed watcher, the Genes client
   through the server after `o91i.9`), then `o91i.14`, `o91i.16`, `o91i.17`,
   `o91i.6`. Guard regressions with counters and broad caps, not tight
   timing gates.
3. **Examples and docs `haxe_ruby-z3lb` (P1-P2, owner goal).** The Gemfile
   line for release consumers (`z3lb.16`), the diagnostic catalogue with a doc
   check (`z3lb.10`), example follow-ups (`z3lb.15`), and the docs index
   (`z3lb.5`). The licence (`z3lb.8`) waits for the owner.
4. **CI and dependency health `haxe_ruby-99t1` (P0 epic, P2-P3 items).**
   Table-driven smoke batteries (`99t1.9`), then browser coverage
   (`99t1.15`), release-consumer follow-ups (`99t1.19`), the npm audit policy
   (`99t1.10`) and compile hermeticity (`99t1.12`).
5. **Migration adoption `haxe_ruby-w7fn` (P1).** Qualify adoption on
   PostgreSQL and MySQL (`zsf.9`, scope waits on `99t1.25`), gate its security
   and support claims (`zsf.10`), then `w7fn.1`.
6. **RailsHx artifact safety `haxe_ruby-fj0j` (P0 epic, P3 items).** Output
   containment and manifest checks (`fj0j.23`, `fj0j.17`, `fj0j.24`,
   `fj0j.25`), HHX URL sinks (`fj0j.28`, `fj0j.29`, `fj0j.30`), and static
   text neutralization inside script and style (`fj0j.14`, `fj0j.22`).
7. **Compiler decomposition `haxe_ruby-0yfx` (P2).** The expression-coupled
   Rails slices (`0yfx.7`), a lowering context instead of static compiler
   state (`0yfx.5`), a precedence-aware printer (`0yfx.9`), and fresh
   decomposition numbers (`0yfx.6`).
8. **Adoption and authoring quality `haxe_ruby-5ef1` (P3).** Rails-owned model
   follow-ups (`5ef1.32`), `form_with model=` follow-ups (`5ef1.33`), typed
   mailer delivery callbacks (`5ef1.50`), then the breadth items under "Later".
9. **Toolchain lifecycle 2027 `haxe_ruby-9rea` (P1, dated).** Remove Ruby 3.3
   by 2027-03-31 and move the release toolchain to Node 24 before 2027-04-30;
   schedule both no later than February 2027. Qualify the next Rails line
   (`9rea.3`).
10. **Runtime and std `haxe_ruby-d4ue` (P1 epic, P3 items).** Position reads
    outside character loops (`d4ue.11`), the rest of `haxe.io.Bytes`
    (`d4ue.6`), and a JSON surrogate edge (`d4ue.10`).
11. **Generated Ruby shape `haxe_ruby-xq5l` (P1 epic, P3 items).** Cosmetic
    shape (`xq5l.11`), a versioned runtime copy (`xq5l.4`), the client and
    Turbo facade (`xq5l.8`). Making the namespace root and shell pruning the
    default needs a major release (`xq5l.17`).

## Decisions For The Owner

These change what ships or what the project promises, so they wait for the
owner. Each has a bead with the options.

- The licence of generated output and of the copied `hxruby` runtime
  (`z3lb.8`, P1).
- Whether to claim the `hxruby` name on RubyGems.org (`z3lb.16`).
- Whether to vendor `helder.set` so plain-Haxe client builds need no registry
  download (`99t1.19`).
- The speed targets above (about 1 s warm, about 5 s cold) as the stated goal
  (`o91i`).
- When to cut the next major release, which makes the namespace root and
  type-shell pruning the default (`xq5l.17`).
- Whether CI should block on affected-only lane selection from the
  change-impact observations (`99t1.24`).
- Whether to qualify PostgreSQL and MySQL at runtime, and how far (`99t1.25`).

## Later

- **RailsHx breadth `haxe_ruby-5ef1` (P3).** I18n, caching, JSON API rendering,
  nested attributes, Haxe-position stack traces, the deferred mailer, storage,
  Turbo and engine follow-ups, and the Genes upgrade.
- **Shared warm server in CI** (`o91i.4`), after warm-server correctness.

## Lifecycle Calendar

| Date | Event | Owner bead |
| --- | --- | --- |
| 2027-03-31 | Ruby 3.3 sunset in `lib/hxruby/support_matrix.json`; remove it from the matrix | `haxe_ruby-9rea.4` |
| 2027-04-30 | Node 22 end of life; move the release toolchain to Node 24 first | `haxe_ruby-9rea.5` |
| 2027-10-10 | Rails 8.1 security support ends | `haxe_ruby-9rea.3` |
| 2028-04-30 | Node 24 end of life | `haxe_ruby-9rea.6` |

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
