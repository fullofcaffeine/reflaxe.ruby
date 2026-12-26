# RubyHx And RailsHx Plan

This is the single current plan. It lists the open epics in the order they
should be worked and explains why. Beads (`bd`) own the detail: status,
assignees, acceptance, dependencies, and evidence. This file lists only epic
IDs and the few child IDs needed to explain sequencing. When the order or
scope changes, update this file in the same change that updates the epics.

Last revised 2026-12-26, after v1.60.0: 329 child beads of the epics below are
closed and 68 are open. All but a few open ones are P3. The earlier reasons are
in the [full repository review](reviews/2026-11-29-full-review.md).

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
  remains is documented intentional differences
  (`test/differential/known-differences.json`). The compiler now finds a Rails
  call or type by its owner, not by its name.
- **Emitted-artifact safety.** Literal escaping, output ownership and
  containment, and the HHX URL, style, script and asset sinks fail closed.
  Private methods and instance variables of controllers, mailers and channels
  are no longer public Rails actions (`fj0j.41`, `fj0j.43`). Remaining `fj0j`
  items are P3: narrower holes and diagnostics.
- **CI.** The `npm test` lanes run as seven shard legs
  (`scripts/ci/test-shards.json`), and the Rails runtime lanes run three at a
  time (`99t1.30`), after that job reached its 20-minute limit. Each slice lands
  through its own pull request once its CI is green.
- **Adoption.** A real trial on 2026-12-04 could not add RailsHx to a default
  Rails 8.1 app from the release files. Since v1.28.2, `hxruby:install`
  completes in an existing app without replacing Rails-owned files, both
  targets build from the release ZIP and gem with plain Haxe or lix, and
  [the existing-app guide](add-railshx-to-an-existing-app.md) quotes real
  output. Rails-owned migrations can move to Haxe ownership with a
  digest-bound journal, and the compiler stops on drift instead of
  overwriting them (`zsf.8`, `w7fn.2`, `w7fn.3`).
- **Compiler size.** `RubyCompiler.hx` went from 14,485 to under 7,900 lines as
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
- **Rails breadth.** Since v1.43: Haxe lines in Ruby errors, typed JSON
  responses and request bodies, translations, a typed cache, form choices,
  nested writes, and completion of tags and attributes in HHX.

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

In flight (each with its bead; merge as CI turns green):

| Area | Work | Beads |
| --- | --- | --- |
| Routes | `redirect`, `shallow` and `concern` in the typed DSL | `5ef1.43` |
| Views | Warnings for dropped markup; number values in a `<select>` list | `5ef1.81`, `5ef1.82` |
| Std | `Reflect.fields` keeps the order of a structure | `jlqg.73` |
| Generators | Text defaults of adopted columns; no half-written files | `fj0j.11` |

`jlqg.70` (erased classes in runtime positions) is paused. Its work is not on
`main`.

## Next

In priority order. Pick the first epic with ready beads unless a P0 bug arrives.

1. **Compiler correctness `haxe_ruby-jlqg` (P0 epic).** New wrong-code reports
   first, and keep the differential known-bug list at zero. Then the rest of the
   nullable and Dynamic number cases (`jlqg.122`) and the entry of pure-Ruby
   output (`jlqg.53`).
2. **RailsHx breadth `haxe_ruby-5ef1` (P3, owner goal: a better way to write
   Rails).** Typed factories for tests (`5ef1.79`), typed JSON leftovers
   (`5ef1.80`), the ActionCable client in an importmap app (`5ef1.75`), more
   routes (`5ef1.43`), then DeviseHx and gem contracts (`5ef1.45`, `5ef1.44`).
3. **Compiler speed `haxe_ruby-o91i` (P1, owner goal).** The large costs are
   gone (`docs/performance.md`). Left: manifest hashing in server compiles
   (`o91i.14`), array guards (`o91i.8`), build macros outside their scope
   (`o91i.6`), and an error of a warm client compile that was seen once
   (`o91i.23`). Guard regressions with counters and broad caps, not tight
   timing gates.
4. **CI and dependency health `haxe_ruby-99t1` (P0 epic, P2-P3 items).**
   Hermetic compiles (`99t1.12`), browser coverage (`99t1.15`), and the npm audit
   policy (`99t1.10`).
5. **RailsHx artifact safety `haxe_ruby-fj0j` (P0 epic, P3 items).** The gap
   between check and write in the compiler output (`fj0j.23`), generator
   leftovers (`fj0j.57`), and unit tests for `adopt.rb` (`fj0j.10`).
6. **Toolchain lifecycle 2027 `haxe_ruby-9rea` (P1, dated).** Remove Ruby 3.3
   by 2027-03-31 and move the release toolchain to Node 24 before 2027-04-30;
   schedule both no later than February 2027. Qualify the next Rails line
   (`9rea.3`).
7. **Migration adoption `haxe_ruby-w7fn` (P1).** Qualify adoption on
   PostgreSQL and MySQL (`zsf.9`). A draft lane is ready; the owner decides
   whether the project promises these databases (`99t1.25`).
8. **Compiler decomposition `haxe_ruby-0yfx` (P2).** The expression-coupled
   Rails slices (`0yfx.7`), a lowering context instead of static compiler
   state (`0yfx.5`), a precedence-aware printer (`0yfx.9`), and fresh
   decomposition numbers (`0yfx.6`).
9. **Runtime, shape and docs (P3).** Position reads outside character loops
   (`d4ue.11`), cosmetic shape (`xq5l.11`), a versioned runtime copy
   (`xq5l.4`), and the docs index (`z3lb.5`).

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

- **Deferred Rails surfaces** (`5ef1.6`): mailer, storage, Turbo and engine
  follow-ups, and the Genes upgrade (`5ef1.7`).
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
