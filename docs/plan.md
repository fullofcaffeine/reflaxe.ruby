# RubyHx And RailsHx Plan

This is the single current plan. It lists the open epics in the order they
should be worked and explains why. Beads (`bd`) own the detail: status,
assignees, acceptance, dependencies, and evidence. This file lists only epic
IDs and the few child IDs needed to explain sequencing. When the order or
scope changes, update this file in the same change that updates the epics.

Last revised 2026-12-09 (third pass), after v1.33.0: typed enums, association
readers, JSON diagnostics, idiomatic loops and model statics landed. The earlier reasons are in
the [full repository review](reviews/2026-11-29-full-review.md).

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
  current limit on throughput, so finished branches often land together
  through one integration pull request.
- **Adoption.** A real trial on 2026-12-04 could not add RailsHx to a default
  Rails 8.1 app from the release files. Since v1.28.2, `hxruby:install`
  completes in an existing app without replacing Rails-owned files, both
  targets build from the release ZIP and gem with plain Haxe or lix, and
  [the existing-app guide](add-railshx-to-an-existing-app.md) quotes real
  output.
- **Compiler size.** `RubyCompiler.hx` went from 14,485 to about 9,950 lines as
  migrations, routes and the job and cable declarations moved to their own
  modules, with byte-identical output.
- **Compile speed.** The slow typing came from Haxe 4.3.7 string interpolation
  deep in large files (#127). Cold hello world went from 1.68 to 0.71 s of
  CPU, the todoapp from 2.76 to about 1.5 s, and a warm todoapp compile is
  about 0.47 s (#132). `docs/performance.md` has the numbers and the rules.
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

Landed on 2026-12-09 in v1.30.6 to v1.33.0 (beads closed after green main CI):
`@:railsEnum` over a Haxe enum abstract (`5ef1.18`), fix hints and JSON
diagnostics with stable `RHX` codes (`5ef1.15`, `5ef1.16`), typed association
readers such as `message.user.name` (`5ef1.22`), Array loops as `each`/`map`
(`xq5l.12`), model static variables and their collision check (`jlqg.68`,
`jlqg.79`), model refs rejected as values and template text (`jlqg.78`,
`fj0j.35`), the duplicate todoapp foreign key (`fj0j.38`), and the
`schema.rb` churn (`z3lb.18`).

In flight (each with its bead; merge as CI turns green):

| Area | Work | Beads |
| --- | --- | --- |
| Decomposition | Controller lifecycle out of `RubyCompiler.hx` | `0yfx.1` |
| Tests | Unowned snapshot files fail; example gate gaps; two CI flakes | `z3lb.14`, `99t1.21`, `o91i.18` |

## Next

In priority order. Pick the first epic with ready beads unless a P0 bug arrives.

1. **Compiler correctness `haxe_ruby-jlqg` (P0 epic).** New wrong-code reports
   first, and keep the differential known-bug list at zero. Open items are P2
   and P3: `Std.string` of a class instance (`jlqg.28`), static-init cycles
   (`jlqg.69`), erased classes in runtime positions (`jlqg.70`), and runtime
   requires for the remaining output kinds (`jlqg.76`).
2. **Compiler speed `haxe_ruby-o91i` (P1, owner goal).** Typing is no longer
   the bottleneck. Next: managed-server follow-ups (`o91i.13`), the stage
   benchmark (`o91i.5`), then `o91i.14`, `o91i.16`, `o91i.17`, `o91i.6`.
   Guard regressions with counters and broad caps, not tight timing gates.
3. **Adoption and authoring quality `haxe_ruby-5ef1` (P2).** Namespaced Rails
   apps (`5ef1.8`, `5ef1.9`), redundant `Template.of`
   ascriptions (`5ef1.26`), Rails-owned model follow-ups (`5ef1.32`),
   `form_with model=` follow-ups (`5ef1.33`), then the P3 breadth items.
4. **Examples and docs `haxe_ruby-z3lb` (P1-P2, owner goal).** Merge the
   overlapping interop examples (`z3lb.13`), example test hygiene (`z3lb.14`),
   the Gemfile line for release consumers (`z3lb.16`), a diagnostic catalogue
   with a doc check (`z3lb.10`), and the AGENTS.md split (`z3lb.3`).
5. **RailsHx artifact safety `haxe_ruby-fj0j` (P0 epic, P2 items).** Migration
   table-name and SQLite cascade-rebuild warnings (`fj0j.33`, `fj0j.34`), the
   routes manifest paths (`fj0j.12`) and one view-root resolver (`fj0j.9`) are
   done. Next: `Dynamic` in app-facing std (`fj0j.8`).
6. **Compiler decomposition `haxe_ruby-0yfx` (P2).** The uncoupled slices
   (`0yfx.1`) are extracted, the controller lifecycle last, and special calls
   go through a dispatch table (`0yfx.3`). Declaration AST nodes and
   once-per-file validation (`0yfx.2`) are done. Next are template peepholes
   (`0yfx.4`) and the remaining raw declaration sites (`0yfx.8`).
7. **Generated Ruby shape `haxe_ruby-xq5l` (P1-P2).** The namespace root and
   usage-gated shells ship behind defines (`xq5l.1`, done in v1.34.0); making
   them the default needs a major release (`xq5l.17`). Opt-in protected
   private members (`xq5l.5`, `xq5l.18`), Rails-mode output shape (`xq5l.9`),
   enum switch bindings (`xq5l.10`), opt-in pruning of unused reflection
   metadata (`xq5l.3`) and one shared runtime for two outputs in one process
   (`xq5l.7`) are done. What remains needs the major release (`xq5l.17`).
8. **CI and dependency health `haxe_ruby-99t1` (P2).** json 3 is supported
   (`99t1.11`, Rails 8.1.4 or later); a doctor warning for older Rails with
   json 3 (`99t1.22`), CI sharding (`99t1.8`), table-driven smokes
   (`99t1.9`), browser coverage (`99t1.15`), release-consumer follow-ups
   (`99t1.19`), a lane that runs generated RSpec output (`99t1.20`).
9. **Toolchain lifecycle 2027 `haxe_ruby-9rea` (P1, dated).** Remove Ruby 3.3
   by 2027-03-31 and move the release toolchain to Node 24 before 2027-04-30;
   schedule both no later than February 2027. Qualify the next Rails line
   (`9rea.3`).
10. **Runtime and std `haxe_ruby-d4ue` (P2).** Character loops over non-ASCII
    text (`d4ue.3`), hot-path scaffolding (`d4ue.4`) and opt-in direct reads of
    literal-only structure fields (`d4ue.7`) are done. Next: position reads
    outside character loops (`d4ue.11`).
11. **Migration adoption `haxe_ruby-w7fn` (P2).** Digest-bound ownership
    transfer with journal recovery (`zsf.8`) and the compiler drift, clean,
    and stale-deletion stop for transferred migrations (`w7fn.2`) are done.
    Next: `zsf.9` and `zsf.10` in dependency order, then `w7fn.1`; a verified
    rewrite review for transferred migrations is `w7fn.3`.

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
| 2028-04-30 | Node 24 end of life | `haxe_ruby-9rea.6` |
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
