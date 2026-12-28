# RubyHx Testing Strategy And Agent Feedback Loops

This is the repository-wide testing contract. It explains how contributors and
automated coding agents should get fast feedback without confusing a small
local check with release-grade evidence. Rails-specific test-layer choices
remain in [RailsHx Testing Strategy](railshx-testing-strategy.md).

The five claim-bearing surfaces and their independent status, owners,
commands, examples, and residual risks live in
[RubyHx testing scorecards](testing-scorecards.md). The
[2026-08-01 convergence review](reviews/testing-strategy-review-2026-08-01.md) records
the incremental audit, red-state proof, oracle, tracer bullet, timings, and
deferred Beads. Do not replace those scorecards with one aggregate pass rate.

## Practical Model

One test command cannot serve every timescale well:

```text
edit
  -> changed semantic-owner test
  -> fast repository canary
  -> affected high-fidelity evidence
  -> full clean matrix
  -> exact-commit release proof
```

A **semantic owner** is the smallest test that directly owns the behavior being
changed. For example, `test:turbo-streams` owns typed Turbo stream lowering and
its Rails consumption seam; `test:ruby-ast` owns generic Ruby AST child and
printer invariants. Agents should run that focused owner during implementation,
then widen evidence as the change stabilizes.

The fast canary answers “did this checkout break across several central
boundaries?” It does not answer “is this change complete?” or “is every public
compatibility claim proven?”

## Independent Evidence Axes

Keep these results separate. A pass on one axis cannot substitute for another.

| Axis | Positive contract | Representative current evidence |
| --- | --- | --- |
| Portable Haxe | Haxe behavior preserved by the `portable` profile executes as Ruby. | Upstream `unitstd`, JSON issue parity, filesystem parity, core/runtime smokes. |
| Ruby compiler/native | Ruby-shaped calls, blocks, keywords, modules, facades, AST structure, and `ruby_first` behavior remain correct and idiomatic. | Compiler/AST tests, focused generated-shape and runtime smokes, snapshots, Ruby facade gates. |
| RailsHx | Rails consumes generated models, controllers, templates, jobs, mail, storage, Turbo, ActionCable, routes, and generators normally. | Focused compile/smoke tests plus mandatory Rails runtime lanes. |
| Browser/production | The canonical app works through a browser and deployable production build. | Playwright sentinel and production dogfood. |
| Distribution/release | Consumers receive reproducible, complete artifacts built from the exact tested commit. | Haxelib/gem package checks, security gates, release contracts, immutable hosted-release verification. |

The current upstream Haxe lane is meaningful partial evidence, not complete
official Haxe 4.3.7 qualification. It runs 44 active official-derived `unitstd`
fixtures, plus adjacent JSON issue and filesystem cases. Shared top-level
`unit.TestMain` classes and the general issue corpus remain staged work. One
public-install tracer now exercises representatives from both families and the
active unitstd lane, but it is deliberately not a full baseline.

The active inventory is pinned to official Haxe 4.3.7 commit
`e0b355c6be312c1b17382603f018cf52522ec651`. Of 67 official `unitstd` files, 44
are active in this bounded lane and 23 are explicitly inactive. One active
fixture is byte-identical, 34 are formatter-only adaptations, and nine are
Ruby-lane adaptations with reasons, owners, and reviewable patches. Exact
upstream/local/diff hashes and 2,264 post-macro active assertion identities are
checked by `npm run test:unitstd-provenance`. Inactive, adapted, and
repository-authored cases never inflate the unmodified-official count.

## Feedback Rings

Budgets below are initial targets. Promote them to p50/p95 service objectives
only after enough comparable local and hosted samples exist.

| Ring | Use | Current command or owner | Evidence and limitation |
| --- | --- | --- | --- |
| R0 focused/editor | Every meaningful edit | `npm run test:<semantic-owner>`; advisory `npm run test:change-impact-explain -- --path <path>`; `hxruby:dev` for generated app rebuilding | Fastest localization. Explain mode recommends evidence but neither executes nor suppresses tests; the app watcher rebuilds affected HXML targets. |
| R1 local canary | After a coherent edit burst and before widening | `npm run test:agent-smoke` | Fixed checkout canary with per-stage timings and real Ruby execution. Warm state is allowed; not public-package or full qualification evidence. |
| R2 required PR | Clean primary merge evidence | Every `npm test` lane, run as [CI test shards](#ci-test-shards), plus independent jobs | Lanes that start Ruby run on all three Ruby branches; the other lanes run once, on Ruby 3.4. No blocking affected-test selector exists yet. |
| R3 affected extended | Framework, browser, production, package, capability, or secondary-profile risk | Focused Rails runtime, Playwright, production, package, security, and release-contract commands | Run when the changed contract needs them; canonical CI currently runs the major product lanes broadly. |
| R4 main full | Full current repository backstop and selector audit | Canonical main workflow | All 21 jobs (including the observe-only correlator) and supported Ruby branches; the pre-observer, pre-shard baseline of 19 recent successful main samples has p50 40.2 minutes and p95 50.0 minutes. |
| R5 release | Published compatibility and artifact proof | Gated final release job after every required dependency | Exact tested SHA, cold rebuild, reproducible artifacts, security, immutable hosted release; never derived from R1/R2 selection alone. |

The cooperative `npm run test:queued` lease only prevents simultaneous local
Haxe-family full suites from competing for CPU, memory, and disk. It does not
change selection, cache results, or contribute additional correctness evidence.

## Agent Loop

### Behavior-first change contract

For every meaningful bug fix or behavior change, record the following before
broad automation: preconditions/input, compilation or action path, observable
result, error/edge behavior, owning product surface, and protected claim. Bead
acceptance criteria, a compact scenario table, or fixture metadata is enough;
Gherkin is not required.

Use the smallest faithful owner as the inner TDD loop: show it red for the
intended reason, implement the change, make it green, refactor, then run the
next real boundary. Record the failing command and concise failure in the Bead,
PR, or durable implementation note. A separate red commit is optional. When a
high-level Rails/browser/consumer test reveals a stable compiler or generator
defect, retain the representative real-boundary proof and add a focused
deterministic regression at the semantic owner.

Every new or materially changed expected result must identify an independent
oracle: a specification, manually reviewed minimal expectation, pinned
reference implementation, invariant/property, provenance-backed golden, or
real consumer behavior. The implementation under test must not generate its
own expectation. Snapshot changes require semantic review plus target
syntax/runtime evidence when those are part of the claim.

Every file below `test/snapshots/m1` must have an owner. `npm run
test:snapshots` fails when a case directory contains a file that the case in
`scripts/ci/snapshot-harness.js` does not list, or when a directory is neither a
case nor an entry in `externalSnapshotOwners`. An unlisted file is never
compared, so it stays in the tree after the compiler stops writing it.

A program that must not compile is a directory in
[`test/fixtures/negative`](../test/fixtures/negative/README.md) with real Haxe
files and the expected diagnostics. `npm run test:negative` finds the cases, so a
new case needs no script. Run one case with
`npm run test:negative -- <area>/<case>`. An example can also keep a mistake in its
own `negative/` directory, next to the claim in its README
(`scripts/ci/lib/negative-fixtures.js`).

For a new capability, prove one narrow real tracer bullet before multiplying
fixtures. The usual compiler path is authored Haxe -> custom backend -> Ruby
syntax/build check -> real MRI observation; add package, Rails, or browser
boundaries only when the capability claims them. Assign every assertion to the
lowest layer that can still observe its defect class.

Use this sequence for implementation work:

1. Classify the change by semantic owner and evidence axes before editing.
2. Add or tighten the focused regression first. For a runtime claim, execute
   generated Ruby or Rails; source compilation and snapshots alone are not a
   runtime pass.
3. Run the focused owner after each coherent edit. Do not run `npm test` after
   every keystroke.
4. Run `npm run test:agent-smoke` after the focused test is green. Read
   `test/.generated/test-loop/agent-smoke.json` when timing, toolchain identity,
   or the first failing stage matters.
5. Run affected snapshots, negative diagnostics, Rails, browser, production,
   package, security, or release-contract tests according to the changed
   boundary.
6. Before claiming a compiler/framework slice complete, run the unchanged full
   local contract with `npm run test:queued`, plus mandatory Rails runtime and
   any applicable browser/production lanes.
7. Treat canonical exact-SHA CI as the authoritative clean matrix. A local
   canary or warm watcher never authorizes a release.
8. For compiler representation, runtime, ABI, package publication, security,
   migration, or public-claim changes, perform a separate review pass after
   implementation. Challenge red sensitivity, oracle independence, negative
   cases, mocked boundaries, selector omissions, scorecard laundering, and
   overbroad wording; record findings and dispositions.

### Failure and stopping rules

- Stop feature expansion when any applicable required test is red. Fix it or
  record a real external blocker before starting another slice.
- A failed canary stage remains nonzero and stops later stages. There are no
  automatic retries that turn red into green.
- An unsupported capability, quarantine, harness adaptation, or unexecuted test
  is not a compatibility pass.
- Unknown ownership, compiler-wide lowering, runtime/helper, std override,
  profile, test-runner, manifest, toolchain, package, or release changes must
  expand to broader/full testing.
- Preserve generated failure artifacts and the first actionable diagnostic.
  Do not refresh snapshots or weaken upstream assertions merely to obtain green.
- Do not optimize toward assertion count or a geometric test ratio. Review
  stable behavior owners, unique failure yield, escaped defects, diagnosis
  time, claim coverage, provenance, and maintenance cost. Formatting, lint,
  schema/freshness, workflow-policy, security, and manifest checks are the
  static floor and stay outside behavior-layer ratios.

## R1 Agent Canary

`npm run test:agent-smoke` intentionally reuses existing tests in cheap-first
order:

1. profile resolution and conflict diagnostics;
2. Ruby AST printer/child/scope contracts;
3. minimal Haxe compile, Ruby syntax, and Ruby execution;
4. portable/native exception behavior;
5. broader upstream JSON cases including issue regressions;
6. filesystem and binary-I/O capability behavior;
7. all currently enabled/adapted upstream `unitstd` fixtures.

An initial warm local sample on 2026-07-30 measured the seven underlying stages
at approximately 22 seconds total: profile 1.3s, AST 0.3s, hello-world 2.7s,
exceptions 2.8s, JSON 2.8s, filesystem 2.9s, and unitstd 9.0s. This is one
machine sample, not a p50/p95 promise. The complete snapshot aggregate measured
178 seconds in the same session, so snapshots remain affected/full evidence
rather than an unconditional R1 stage.

Nineteen recent successful canonical-main workflows provide an initial hosted
baseline: p50 40.2 minutes and p95 50.0 minutes from workflow start to
completion. This workflow-level sample does not yet separate queue, setup,
time-to-first-actionable-failure, or per-stage critical-path contribution; the
ownership/selector instrumentation stage must add those measurements before CI
is reshaped.

The canary report records source SHA, dirty state, exact Node/npm/Haxe/Ruby
versions, stage durations, exit results, selected stages, and the important
omitted evidence. `npm run test:agent-smoke-contract` executes a synthetic
failure and proves the runner returns nonzero and does not execute later stages.

## CI Test Shards

CI does not run `npm test` as one command. The `test` job of
`.github/workflows/ci.yml` splits the same lanes into shards, and
[`scripts/ci/test-shards.json`](../scripts/ci/test-shards.json) is the machine
authority for the split. It lists every lane of `npm test` once, in the same
order, with its Ruby sensitivity, its shard, and the reason for the
classification. `npm test` stays the complete local chain.

A lane is **Ruby-sensitive** when Ruby runs anything that the lane checks: it
executes or syntax-checks generated Ruby, runs the `HXRuby` runtime, runs a Ruby
test, or runs a Ruby generator or gem tool. Ruby parsing and behavior can differ
between Ruby 3.3, 3.4, and 4.0, so these lanes run on every CI Ruby branch. A
lane is **Ruby-insensitive** when it only compiles Haxe, runs Haxe on the
interpreter, compares text, or reads files. These lanes run once. Reading the
Ruby version for a report does not make a lane sensitive. `test:snapshots` is
the one insensitive lane with a Ruby step: the route-extern generator, which
`test:routes-generator` runs on every Ruby line with the same fixtures. When a
lane is in doubt, it is sensitive. Most compile batteries also run their
generated Ruby, so they are sensitive; the insensitive lanes are about one
sixth of the suite time.

| Shard | Ruby branches | Lanes | Hosted estimate |
| --- | --- | --- | --- |
| `compile-contracts` | 3.4 (one primary branch) | Haxe compiles and diagnostics, interpreter tests, snapshots, negative cases, static checks | 7.5 to 8.5 minutes |
| `ruby-compiler` | 3.3, 3.4, 4.0 | Ruby-sensitive compiler, runtime, std facade, Rails lowering, generator, migration, and package lanes | 7 to 11 minutes |
| `ruby-rails` | 3.3, 3.4, 4.0 | Ruby-sensitive ActiveRecord, ActionController, ActionMailer, ActiveJob, ActiveStorage, todoapp, Rails integration and interop, and routes lanes | 5.5 to 8 minutes |

The estimates are the per-lane times of main run
[`50960609222`](https://github.com/fullofcaffeine/reflaxe.ruby/actions/runs/50960609222),
summed per shard, plus about 35 seconds of setup per job. In that run one
runner needed 15.4 to 23.4 minutes for the whole chain. The estimates are not a
service objective. The values for `compile-contracts` and `ruby-rails` are newer.
They start from main run
[`51361825251`](https://github.com/fullofcaffeine/reflaxe.ruby/actions/runs/51361825251)
and are changed by calculation, not measured, for the negative compiles that moved
from `ruby-rails` (four to six minutes on each Ruby branch) to `test:negative` in
`compile-contracts` (about one minute). The 7 legs replace 3 legs of the whole
chain and use slightly less runner time in total.

The release job needs `test` as one dependency. GitHub reports one result for a
matrix job, and that result is `success` only when every leg succeeded: in run
[`48387932246`](https://github.com/fullofcaffeine/reflaxe.ruby/actions/runs/48387932246)
only the Ruby 4.0 leg failed, and the change-impact observer recorded
`test: failure` from the `needs` context.

Run one shard locally exactly as CI does:

```bash
node scripts/ci/run-test-shard.js --list                       # shards and lanes
node scripts/ci/run-test-shard.js --shard compile-contracts
node scripts/ci/run-test-shard.js --shard ruby-rails --jobs 3    # three lanes at a time
node scripts/ci/run-test-shard.js --shard ruby-rails --dry-run   # lanes only
```

The runner runs the lanes of the shard in `npm test` order, stops at the first
failing lane with that lane's exit code, and writes
`test/.generated/test-shards/<shard>.json` with each lane's duration.

In CI, a shard with `jobs` in the manifest runs that many lanes at a time.
`--jobs 3` does the same on your computer. Every lane then runs, also after a
failure, and the runner prints the output of a lane in one piece when it ends.
Two fields of a lane keep this reliable:

- `alone` lanes run first, one after another. Use this for timing, compiler
  pools, packaging, or rebuilding shared inputs. For example,
  `test:rails-integration` rewrites the todoapp Gemfile before other lanes read
  it. Any prerequisite of an `alone` lane must also run alone.
- `uses`: the lane writes a directory that other lanes write too. Lanes with the
  same value never run together.

A new lane needs neither when it writes only to its own directory below
`test/.generated` or to a temporary directory.

A lane that reads what an earlier lane wrote declares it with `requires`, and
the prerequisite must appear earlier in the same shard. For example,
`test:public-install-official:reuse` installs the ZIP that
`test:haxelib-package` built. A shard on a fresh runner sees only the files of
its own lanes, so a new dependency between lanes needs the same declaration.

Before it runs a lane, the runner checks the manifest against `package.json`.
A lane added to `npm test` without a manifest entry, a removed lane, a duplicate,
a change of order, or a Ruby-sensitive lane in the one-branch shard stops every
shard. `npm run test:test-shards` (part of `npm test`) runs the same check with
negative cases, expands the `test` job matrix with GitHub's `include` rules, and
proves that each shard runs on the Ruby branches its coverage names: every
support-matrix CI branch, or one primary branch. To add a lane, add it to
`npm test` and add its entry at the same position in the manifest.

The job for the Rails runtime lanes runs `npm run test:rails-runtime:parallel`
(`scripts/ci/run-rails-runtime.js`). It reads the lanes from
`test:rails-runtime` in `package.json` and runs three at a time. The first lane
installs the Rails gems, so it runs alone, and the lanes that share the generated
todoapp run in order. The job goes through every lane, also after a failure, and
prints the output of each lane in one piece. A new lane needs a directory of its
own under `test/.generated`; if it must share one, add it to the list in the script.

## Compiler Messages In The Docs

README.md, `docs/**` and `examples/**/README.md` show mistakes together with the
compile error that each one causes. `npm run test:docs-diagnostics` makes each
mistake in a copy of its source, compiles it, and fails when the text is not
what the compiler prints. It also compiles the correct snippets next to them.
Historical records (`docs/reviews/`, `docs/plan.md`, dated review documents) are
not checked.

The mistakes are in
[`test/docs_diagnostics/cases.json`](../test/docs_diagnostics/cases.json). A case
has an `id`, a `base` directory (an example, or the small app in
`test/docs_diagnostics/app`), and `edits`: the text to replace and the new text.
The text must be in the file exactly once. A case with a `title` is also on the
page [Diagnostic Examples](diagnostic-examples.md); with `"warning": true` the
compile must pass.

A mark in an HTML comment connects the Markdown to a compile. Readers do not see
it. Put it on the line before a fenced block, or directly after an inline code
span:

| Mark | Meaning |
| --- | --- |
| `<!-- error: ID -->` | The compile of the case `ID` prints this text. With more than one ID, each line of the block is one message. On a `haxe` block: the case compiles these lines. |
| `<!-- compile: SLOT -->` | The snippet compiles. A slot is a place in a source tree; `cases.json` names the slots. The lines after a comment `// Rejected`, `// RHX2041`, `// Compile error: "..."` or `// Error: "..."` must fail, with that code or text. `<!-- compile: SLOT rejected -->`: each line must fail. |
| `<!-- source: PATH -->` | Each line of the snippet is in the file, in this order. |
| `<!-- unchecked: REASON -->` | Nothing checks the text. It can also stand before a table or a paragraph. |

In a quotation, `…` or `...` stands for text that you leave out, and white space
is free. When you quote a position (file, line, and characters), the check
compares it too.

If you quote a message and forget the mark, the check fails and names the file
and the line. The same is true for a Haxe snippet with rejected lines, and for a
Haxe snippet in a section that quotes a message. The check finds messages by
their text: the fixed parts of the messages in `src/` and `std/`, and the usual
Haxe errors. A message that it does not know, or a paraphrase, is not found. A
`Try it:` comment in an example needs a `tryIt` entry in a case.

To add a message: add a case, run
`node scripts/ci/docs-diagnostics-check.js --only ID` to see the compiler output,
copy the text, and add the mark. After a change of a message, a case, or a
source, run `node scripts/ci/docs-diagnostics-check.js --write` to update the
page. `--list` prints every mark.

The other half of each claim is what plain Rails does with the same mistake.
[`test/plain_rails_claims_test.rb`](../test/plain_rails_claims_test.rb) shows it
in one small Rails app without Haxe (`npm run test:plain-rails-claims`, part of
`npm run test:rails-runtime`). When you write that Rails raises an error, or that
it says nothing, add a test there.

Each case is a cold compile, because a compile stops at its first error, and four
run at once. The check starts no compile server. A server does not repeat a macro
warning for a module that it kept, and it answers with success and no output
when the directory of its last compile was deleted.

## Interpreter-Versus-Ruby Differential Lane

`npm run test:differential` runs each program in `test/differential/` on the
Haxe interpreter (`haxe --interp`, the oracle) and as Ruby compiled under both
profiles, and compares stdout and exit status. It finds a class of defect that
snapshots accept: generated Ruby that loads and runs but computes a wrong
value.

- Programs that differ today are listed in
  `test/differential/known-differences.json` with a one-line reason. The list is
  shrink-only: the lane fails when an unlisted program differs, and also when a
  listed program now matches, so a corrected bug must leave the list.
- Documented profile contracts (for example Ruby's floor modulo for `%` under
  `ruby_first`) are listed separately as intentional differences with a
  document reference. They are not bugs.
- The interpreter is one Haxe target, not the specification. Float text, Int
  width, and unspecified ordering are oracle caveats, not automatic defects.

The lane is not part of `npm test`. The hosted workflow runs it in its own
`differential` job on Ruby 3.4. How to add a fixture, the oracle
caveats, and fixture provenance are in
[`test/differential/README.md`](../test/differential/README.md).

## Warm Compile-Server Parity

`npm run test:warm-server-parity` (`scripts/ci/warm-server-parity.js`, part of
`npm test`) proves that a compile through the Haxe compile server
(`haxe --wait`, `haxe --connect`) writes the same output tree as a fresh
compile of the same sources. Every other lane starts a new compiler process
for each compile, so none of them can see output that depends on what an
earlier compile left in the server.

The gate starts one server for each scenario. For each step it edits a copy of
the fixture, compiles it through the server into one long-lived output
directory, compiles it without the server into an empty directory, and compares
the two trees byte for byte. Only the build counter `id` in
`_GeneratedFiles.json` may differ. The exit status and the printed diagnostics
must be equal too. For a step with `anyOrder` the lines may be in another
order: a partial rebuild prints the messages of the modules that Haxe typed
again first, and then the kept warnings of the other modules. A compile that
fails must leave the output of the last good
compile unchanged. The gate stops when an edit does not change the output of
the fresh compile, because such a step proves nothing. Two steps with the same
sources and options share one fresh compile.

| Scenario | Source | Steps |
| --- | --- | --- |
| `pure` | `test/warm_server_parity/pure` | Add, rename and delete a class; edit a method body; add and remove a static-initializer dependency; add and delete an enum. Each step also runs `ruby run.rb`. |
| `session` | `test/warm_server_parity/session` | Make and correct a Haxe type error and a Ruby compiler error; change declarations in the correction; change the profile, `reflaxe_ruby_string_key_structures` and Rails mode, and change each back; answer editor completion between compiles, for an unsaved buffer and after an edit that no compile has seen. |
| `rails-session` | `test/warm_server_parity/rails` | Make and correct errors with an `RHX` code; add and remove a `reflaxe_ruby_strict_*` define that turns a warning into an error; answer completion inside an HHX view; change, delete and restore a Rails-owned ERB partial. |
| `warnings` | `test/warm_server_parity/warnings` | Each kind of warning that is printed while Haxe types a module: the RailsHx macros and those of Haxe. Compile without a change and after an edit in another file; make and correct an error in that file; correct two of the faults. |
| `editor` | `test/warm_server_parity/editor` | Send hover, go to definition, completion, signature help and find references at each kind of `${...}` expression in an HHX view, with a saved and an unsaved buffer, and once without a server. Each answer must be about the source text at the cursor. Then make and correct a type error in the markup and check its exact position. |
| `projects` | `test/warm_server_parity/pure`, two copies | Two projects alternate on one server. Each has its own `build.hxml`, the same relative output path and the same module names, and finds the compiler with `-lib` through a Haxelib repository. One project gets an error, a new output directory and a class path that shadows a class. |
| `rails` | `test/warm_server_parity/rails` | Add and delete an `@:railsTemplate` view, a controller and a model; edit a controller body; add a migration whose model the app does not use, and edit that model. Each step also checks that `.railshx/manifest.json` lists exactly the files on disk with the checksum of their bytes. |
| `cli` | `examples/rubyhx_cli` | Edit a method body in two files, then run the CLI. This is the review reproduction: the edit dropped about 50 requires from the loader. |
| `todoapp` | `examples/todoapp_rails/src` | Edit a controller body; add and delete a view. |
| `client` | `examples/todoapp_rails/src` with its `build-client.hxml` | The Genes browser build: JavaScript modules, source maps and, in two steps, `.d.ts` files. Compile without an edit; edit a function body and undo it; make and correct a type error; add, rename and delete a module; call a function that dead code elimination had removed from a module that does not change; add and remove an `@:expose` export; change the extension of the entry file. One new module has a warning of the Haxe typer while another file changes. |

Two more checks keep the gate honest:

- Negative control. The `cli` scenario runs once more with the test-only define
  `reflaxe_ruby_unsafe_partial_server_generation`, which restores Reflaxe's
  partial generation. That run must differ from a fresh compile. If it does
  not, the server no longer reuses modules in this harness and the gate proves
  nothing. A first version of the harness shared one server between all
  scenarios and passed for that reason.
- No `@:persistent` in `src/` or `std/`. Haxe initializes the static variables
  of macro code again for each compile, so compiler state starts empty without
  a reset function. `@:persistent` is the one way to keep a value, and the
  compiler has no use for it.

The fix that this gate protects is in
`src/reflaxe/ruby/compiler/RubyCompileServerPolicy.hx`: the Ruby target always
generates the whole program. The same file makes the class paths a define,
because the Haxe server finds a kept module by its name and the defines only:
without it, a second project with the same defines got the classes of the first
one. The `client` scenario protects `std/reflaxe/js/GenesServerPolicy.hx`: on a
server, Genes skips each module that Haxe did not type again. The gate empties
the client output directory before each compile, as the todoapp watcher does,
so a skipped module is a missing file. Use `--only NAME`, `--keep-going` and `--timings`
to work on one scenario.

## Editor Requests

`npm run test:editor-requests` (`scripts/ci/editor-requests-smoke.js`, part of
`npm test`) sends the requests of an editor to the real todoapp and to a new
starter app: completion, the type under the cursor, go to definition, find
usages, signature help, and the errors of one file. Each app has its server
build and its browser build, and each build has a compile server of its own.

Haxe answers an editor with a compile that types only a part of the program, and
the build macros run in it too. Such a macro can work in every compile and still
end every request. So the gate has a table of requests with the names that each
answer must have, and it sends them in four states: before the first compile,
after an edit of a model that most classes use, with unfinished code at the
cursor, and with faults in other files. It also checks that each fault is shown
in its own file.

Add a request to the table when you add a build macro or a DSL. Give the name of
a build to run one build: `npm run test:editor-requests -- "starter client"`. A
second argument selects the requests with that text in their label.
The `editor` scenario of the warm-server gate owns the exact positions in
markup.

## Compiles Without Output

`npm run test:no-output` (`scripts/ci/no-output-smoke.js`, part of `npm test`)
proves that a compile with `--no-output` changes no file and reports what an
ordinary compile reports. It uses a plain Ruby program, the todoapp, and a new
starter app, whose output directory also holds its sources. The gate compares
the names, bytes and times of the whole directory before and after, with no
earlier output, after an edit, and with a hand-written file in the way. It
compiles without a server and through one. An ordinary compile on the same
server must then write the same files as a fresh compile.

The code is in `src/reflaxe/ruby/compiler/RubyCheckOnlyOutput.hx`. Code that
writes a file outside the output step of Reflaxe must ask it first.

## Managed Compile-Server Lifecycle

`npm run test:compile-server` (`test/compile_server_test.rb`, part of
`npm test`) owns the process lifecycle of the compile server that the RailsHx
watch and dev commands manage (`lib/hxruby/compile_server.rb`). The parity gate
above proves that warm output is correct; this lane proves that the watcher
uses, replaces and removes its server correctly. It runs the real
`rake hxruby:watch` against a copy of `test/warm_server_parity/pure` and
checks, with rebuild-line counts and output-tree comparisons and no timing:

- the first rebuild and a rebuild after an edit report `(server)`, and the
  output tree equals a direct compile each time
- a server that is killed between rebuilds gives a `(direct: <reason>)`
  rebuild with the same output, then a background restart, then `(server)`
  again
- an edited `build.hxml` changes the digest, so that rebuild is direct and
  the old server is replaced
- `HXRUBY_NO_SERVER=1` keeps every rebuild direct and creates no ownership
  file
- after `SIGTERM` to the watcher, no recorded server pid is running and the
  ownership file is gone
- `stop` kills a leftover process only when the ownership file proves it
- the client target has a server of its own, its output equals
  `hxruby:compile:client` after the output directory was deleted, and it falls
  back and recovers without the Ruby server
- an edit that breaks both targets reports both errors with their
  `[hxruby] hint:` lines through the servers, and a warning of a good compile
  is printed
- a served compile that passes its deadline is stopped with its child processes
- a client build that does not call the library macro that Genes needs on a
  server stays direct
- a project directory that is deleted and made again leaves the server without
  a working directory; Haxe then answers with status 0 and no output, and the
  rebuild goes direct because the health probe fails
- a second save of a file in the second in which a compile read it reaches the
  server, which compares file times in whole seconds
- `hxruby:dev` hands both servers to its child watcher
- the command line that the Node-owned todoapp watcher uses serves, falls
  back and stops, and a background restart does not start a server after
  `stop`
- a `haxe` that cannot serve still compiles directly, with one message
- after three failed starts a session stops starting servers, says so once,
  and a new session tries again
- with plain Haxe, an edit in a library classpath that `haxelib path` gives
  changes the digest

`npm run test:development-watcher` sets `HXRUBY_NO_SERVER=1`, because its fake
`haxe` records invocations and cannot be a server. It owns the parallel
compiles: both targets of one edit run at the same time, their output does not
mix, an error in one or both is reported with the result of the other, and a
signal during the compiles leaves no process. It also owns the target
rule (which targets an edit rebuilds, from the Haxe dependency dumps): the
Ruby test drives the packaged watcher with compile callbacks that write the
dumps, and `scripts/ci/todoapp-watch-targets-check.js` checks the same rule in
the Node todoapp watcher.

## Current-State Gap Matrix

Evidence labels mean: **Observed** was read or executed in this checkout;
**Inferred** follows from observed structure but was not directly executed;
**Unknown** is not currently established.

| Layer | Existing evidence | What it proves | Gap and next owning seam |
| --- | --- | --- | --- |
| Compiler internals | **Observed:** AST, naming, decomposition, structural-reference, loop, diagnostics, callable tests, and advisory ownership mapping | Focused compiler invariants and conservative reverse-dependency recommendations | Compiler-core changes deliberately select every backstop; finer ownership requires miss evidence before narrowing. |
| Positive/negative source | **Observed:** many focused smoke scripts and invalid fixtures | Typed success and fail-closed diagnostics for shipped slices | Stable test IDs and aggregate timing are inconsistent across scripts. |
| Generated shape | **Observed:** committed deterministic snapshots; 178s local sample | Reviewable exact output and repeat generation | Too slow for unconditional R1; affected selection is not yet automated. |
| Target build/runtime | **Observed:** Ruby syntax checks and execution in focused lanes plus one isolated public-install tracer | Generated Ruby is accepted and behaves correctly for those bounded slices | The public-install tracer is representative, not full qualification. |
| Official Haxe | **Observed:** 44 active official-derived unitstd fixtures with exact provenance and active identities, JSON/filesystem parity, and public-install representatives from shared top-level, unitstd, and general-issue families | Partial portable runtime evidence through checkout and installed-package paths | The remaining shared classes, general issue corpus, and 23 inactive official files remain incomplete. |
| Rails/framework | **Observed:** focused smokes, snapshots, three-version runtime matrix | Rails consumes supported generated seams | Separate axis is healthy; do not count it toward portable Haxe pass totals. |
| Browser/production | **Observed:** Playwright and production dogfood | User-visible and deployable app paths | Expensive by design; select locally by affected product boundary while retaining canonical backstop. |
| Package/install | **Observed:** Haxelib ZIP, gem, package consumers, public upgrade | Current artifact shape and selected consumer paths | R1 uses checkout paths and must not be described as package-install evidence. |
| CI/release | **Observed:** 21-job exact-SHA workflow with sharded `npm test` lanes, and immutable releases | Clean supported matrix and publication policy | PR and main share the full sharded shape; affected-only selection waits for selection observation data (`haxe_ruby-99t1.24`). |
| Agent efficiency | **Observed:** app watcher, heavy-run lease, measured R1 canary, and explain-only change-impact reports | Faster app rebuilds, contention control, quick cross-boundary feedback, and reviewable selected/omitted reasons | Selection is not blocking (the decision is tracked in `haxe_ruby-99t1.24`); rolling p50/p95, automated cross-job miss history, and flake history remain future evidence. |

## Staged Consolidation

1. **Instrument and establish R1.** Keep `npm test` authoritative, add the
   measured canary/report and failure-propagation contract, and collect initial
   timings.
2. **Harden official-source provenance** (`haxe_ruby-xm15`). Completed by the
   exact baseline, upstream/local hashes, six adaptation patches, active
   assertion identities, fail-closed inventory, and review-only sync.
3. **Add the public-install representative smoke** (`haxe_ruby-8dfj`).
   Completed: one command now installs the release-shaped ZIP in an isolated
   Haxelib repository, compiles pinned shared-language, unitstd, and general
   issue representatives, syntax-checks every generated Ruby file, executes
   MRI, and proves assertion/runtime failures propagate nonzero.
4. **Create an ownership manifest** (`haxe_ruby-28fa`). Completed: stable
   shards now map source owners to local/remote commands, product surfaces,
   axes, profiles, timeouts, artifacts, and safe broad/full fallbacks.
5. **Observe impact selection.** Active in advisory mode: selected and omitted
   shards are emitted with reasons alongside the unchanged full gate. A final
   read-only job correlates all nine hosted backstop conclusions and retains a
   machine-readable per-run artifact for 30 days. Unknown or cross-cutting
   changes select every backstop, known omitted failures are recorded as
   selector misses, and cancelled/skipped lanes remain incomplete evidence.
6. **Reshape CI only from evidence.** Use timing and selector-miss history to
   introduce a clean primary R2 and affected R3 while retaining full
   main/nightly and release backstops. Before promotion, review enough retained
   runs to cover representative owner classes and add a selected-job completion
   aggregator; one green run is not sufficient.

Compatibility wording remains unchanged until the complete applicable official
baseline passes through the public install path.
