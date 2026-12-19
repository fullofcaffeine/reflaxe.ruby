# Full Repository Review, 2026-11-29

Claude Code took over maintenance of this repository from the Codex agents that
built it through `v1.25.1`. This review establishes where the project stands,
finds design flaws and wrong code, and selects the optimizations already proven
in the sibling compilers `../haxe.elixir.codex` and `../genes`. The plan that
follows from it is [`docs/plan.md`](../plan.md). Every finding below has a
Bead; the Bead owns status from here on.

## Method

Eight independent reviewers (Claude Fable subagents) each owned one dimension
and worked read-only against `origin/main` `74a5a677`:

| Dimension | Prefix | Main technique |
| --- | --- | --- |
| Sibling optimization inventory | SIB | Mined elixir/genes commits and docs, diffed vendored Reflaxe and Genes, ran the elixir differential corpus here |
| Compiler architecture | ARCH | Responsibility and coupling map of `RubyCompiler.hx`, fixtures for each architectural defect |
| Differential correctness | COR | About 46 fixtures, `haxe --interp` oracle against compiled Ruby, both profiles |
| Compile-time performance | PERF | Stage attribution with `Sys.time` marks and `-D eval-times`, prototype fixes measured byte-identical |
| Generated Ruby and runtime | RT | Idiom audit of emitted Ruby, scaling benchmarks at n = 1e3..1e5, a 300-probe semantic differential |
| RailsHx layer | RAILS | Hostile-literal fixtures, ownership probes, review of unpushed commit `d388c6ed` |
| CI, tests, dependencies | CI | Per-job and per-script CI timings, audits run locally, Dependabot failure triage |
| Docs, plan, process | PLAN | Claim sampling, link check, Beads graph analysis |

Evidence classes follow the AGENTS.md external-review rules. **Executed**
means the reviewer or the coordinator ran it. **Read** means it was confirmed in
code. **Inferred** means it is plausible but unproven. The coordinator
reproduced the highest-impact claims independently before filing them: the
string quoter, loop closure capture, `haxe.Exception`, do-while, null
concatenation, the quadratic string helpers, the exponential String chain,
increment re-evaluation, and the release-on-push workflow.

The machine was under heavy unrelated load (load average 20-45), so timings
below are reliable as ratios, not as absolute numbers.

## Headline

1. **Core Haxe semantics have wrong-code bugs the suite never caught.** Closures
   created in loops share one variable, `do`/`while` runs as `while`,
   function-typed fields are called as methods, writes to anonymous-structure
   fields crash, `"a" + null` raises, `haxe.Exception` cannot be constructed,
   `++` re-evaluates its target, and static initializers depend on alphabetical
   load order. All were reproduced in both profiles. The missing tool is a
   differential oracle lane, which is what found the same class of bugs in
   haxe.elixir.codex.
2. **RailsHx emits ordinary Haxe strings as live Ruby.** The quoter used at 133
   Rails emission sites does not escape `#{`, so a literal can execute a shell
   command when a view renders. The compiler also overwrites hand-written Rails
   controllers, models, and views without an ownership check.
3. **`main` cannot pass CI today.** New npm and Ruby advisories fail the security
   lane, so every Dependabot PR fails and no release can publish. PR #55 fixes
   this.
4. **Proven sibling optimizations apply directly.** Memoizing `Ref.get()` and
   deleting one unused lowering halves the todoapp cold build with byte-identical
   output. The string runtime is quadratic in exactly the way elixir fixed. A
   warm compile server already gives 0.5-1.6s rebuilds once its stale-file gap
   is closed.
5. **The plan had ended.** All 16 epics were closed and the roadmaps described a
   shipped MVP. `AGENTS.md` told agents to push `main`, which publishes releases.

## Findings

Severity: P0 = wrong code, broken, or security; P1 = major design, performance,
or reliability; P2 = moderate; P3 = minor.

### Compiler correctness (epic `haxe_ruby-jlqg`)

| ID | Sev | Finding | Evidence | Bead |
| --- | --- | --- | --- | --- |
| COR-1 / SIB-1 | P0 | Closures in loops capture one shared variable: Ruby `while` has no per-iteration scope. Constant-bound loops hide it because Haxe unrolls them. | Executed (coordinator reproduced `2,2,2` vs `0,1,2`) | `jlqg.2` |
| COR-2 | P0 | `do { } while (c)` compiles as `while`; the body is skipped when `c` starts false. | Executed | `jlqg.3` |
| COR-3 | P0 | Calls through function-typed class, static, or anonymous fields emit method calls. | Executed | `jlqg.4` |
| COR-4 | P0 | Writing an anonymous-structure field emits `o.x = v` on a Hash and raises. | Executed | `jlqg.5` |
| COR-5 / RT-1 | P0 | `haxe.Exception` cannot be constructed or extended; `previous` and `stack` fail. | Executed (coordinator reproduced) | `jlqg.6` |
| COR-6 | P0 | String `+` with a null String, and Dynamic + Dynamic, raise TypeError. | Executed | `jlqg.7` |
| COR-7 | P0 | Local functions drop optional and default arguments; skipped middle arguments lose defaults. | Executed | `jlqg.8` |
| COR-8 / COR-13 / ARCH-2 | P0 | Member and type names collide after snake-casing (`fooBar`/`foo_bar`, `_x`/`x`, `Foo_Bar`/`FooBar`). Members named like Ruby core methods break constructors and the runtime. `DateTools.format` recurses forever. | Executed | `jlqg.9` |
| COR-9 / ARCH-1 | P0 | `++`/`--` paste the printed target text three times: `arr[next()]++` calls `next()` three times. | Executed; Read `RubyCompiler.hx:3161` | `jlqg.10` |
| COR-10 | P0 | Statement lowering does not unwrap `TMeta`, so loops whose switch uses `break` are refused at compile time. | Executed | `jlqg.11` |
| COR-11 / ARCH-4 | P0 | Static initializers run at `require` time in alphabetical file order; per-file requires are heuristic. | Executed | `jlqg.12` |
| ARCH-3 | P0 | Rails mode suppresses std types but still emits references to them, so code compiles cleanly and fails at runtime. | Executed | `jlqg.13` |
| ARCH-5 | P1 | `htmlEscape` lowering clobbers a user local named `out`; `.5` prints as invalid Ruby. | Executed | `jlqg.14` |
| COR-14 | P1 | Arrays and objects compare structurally where Haxe compares identity. | Executed | `jlqg.15` |
| COR-15 / RT-8 / SIB-2 | P1 | String positions mix codepoints and UTF-16 units across helpers. | Executed | `jlqg.16` (decision) |
| COR-16 | P1 | `cast(x, T)` never throws; `a[-1]` reads from the end. | Executed | `jlqg.17` |
| COR-17 | P1 | The target is typed as `static` but runtime values are nullable. | Executed | `jlqg.18` (decision) |
| COR-18 / COR-19 / RT-11 | P2 | Portable `Std.string`/`trace` formatting, Int wrap, `%`, and small std drift. | Executed | `jlqg.19`, `jlqg.20` |
| SIB-1 (method) | P0 | No differential lane exists; the elixir corpus finds 6 wrong programs here. | Executed | `jlqg.1` |

Held up under test: argument evaluation order, enum switches and patterns,
short-circuit and ternary values, abstracts, generics, inheritance, and local
name hygiene (keywords, uppercase locals, temp-name collisions, shadowing).

### RailsHx emitted-artifact safety (epic `haxe_ruby-fj0j`)

| ID | Sev | Finding | Evidence | Bead |
| --- | --- | --- | --- | --- |
| RAILS-1 | P0 | `quoteRubyStringForCode` escapes only `\` and `"`. ``${"#{`cmd`}"}`` in HHX runs a shell command at render; `#@`/`#$` interpolate; `%>` breaks ERB; migration defaults and `execute` SQL interpolate. The correct escaper already exists in `RubyASTPrinter`. | Executed; Read `RubyCompiler.hx:14468` | `fj0j.1` |
| RAILS-2 | P0 | Hand-written controllers, models, and ERB views are overwritten without a diagnostic. Emitted ERB has no ownership header. | Executed | `fj0j.4` |
| RAILS-4 | P1 | Static attribute values use the Ruby quoter, not HTML escaping. | Executed | `fj0j.2` |
| RAILS-3 | P1 | Statements before `return` in a template are silently dropped. | Executed | `fj0j.3` |
| RAILS-5 | P1 | `javascript_tag`, `highlight sanitize: false`, `${x}` inside `<script>`/`<style>`, and `javascript:` URLs pass typed HHX unescaped and are not named as escape hatches. | Executed (emission); Inferred (Rails helper semantics) | `fj0j.5` |
| RAILS-6 | P1 | The gem pins `prism = 1.9.0` as a runtime dependency for a generator feature. | Read | `fj0j.7` |
| RAILS-8 | P2 | `H.*` calls inside HHX interpolation emit invalid Ruby. | Executed | `fj0j.6` |
| RAILS-9 | P2 | `Dynamic` leaks in `Slot`, `TurboStreams`, `RenderOptions`, `KeyValueStore`, and `ModelMacro`. Update (2026-12-10): confirmed, and fixed except for the session store. `Slot` is an opaque abstract (`Slot.text(...)` passes escaped text to a `<partial>`; in a `<component>` the compiler had replaced any value with the captured children without a word). Turbo Stream actions return an opaque `TurboStream`, and `render({turboStream: ...})` takes one or an array; the explicit form of hand-written markup, a raw HTML sink, is `TurboStream.unchecked(...)`. The forms that worked at runtime (a `String` slot, markup as a Turbo Stream body, an action used as a `String`) still compile in major 1 with deprecation warnings; `-D reflaxe_ruby_strict_slots` and `-D reflaxe_ruby_strict_turbo_streams` make them errors. The other render options are `RenderJson` (still an open payload, but write-only), `RenderLayout` (a `Layout`, a name, or a `Bool`), and `RenderLocals`; hand-written locals, which no `Template<TLocals>` checks, warn by default and fail under `-D reflaxe_ruby_strict_render_locals`. `ModelMacro` widened every non-primitive column type of a model still being built (an enum abstract, `Null<...>` of one) to `Dynamic` in nested association criteria, so whether `where({items: {kind: "box"}})` compiled depended on which model the build reached first; such types now resolve in the model file, and an unresolvable one, or an untyped column with a non-literal initializer, is warning `RHX2016`. Typed inline conversions with an object or array literal used to print a `begin ... end` carrier; `RubyIdentityCarrier` now unwraps those blocks, so the generated Ruby is unchanged. Remaining: `session()` is still `KeyValueStore<Dynamic>`; a model without columns still has `Dynamic` criteria; and in a `<component>` call the compiler still replaces a slot local that is not `Slot.content()` (a deprecated `String`, `Slot.text(...)`, a forwarded slot) with the captured children, where a compile-time error would be clearer. Update (2026-12-10, `fj0j.39`): the session takes typed `SessionKey<T>` keys, made only by factories for value types that the JSON cookie serializer keeps (`String`, `Int`, `Float`, `Bool`, arrays of them), with a checked literal Rails name; a Rails request test round-trips each type through the encrypted cookie. The `String` keys still compile with a deprecation warning and the same Ruby, and fail under `-D reflaxe_ruby_strict_session_values`. Mailer render locals are a `MailRenderLocals` (hand-written locals warn; `-D reflaxe_ruby_strict_mail_render_locals`). A model without columns keeps `Dynamic` criteria with warning `RHX2017` (`-D reflaxe_ruby_strict_model_criteria` rejects criteria on it), because such code compiled and works when the column exists. A `<component>` slot local other than `Slot.content()` is a warning, an error under `-D reflaxe_ruby_strict_slots`. Generated Ruby for existing code is unchanged. Still open: the `Association<Self, Dynamic>` argument of `includes`/`preload`/`joins`/`eagerLoad`. Update (2026-12-10, `fj0j.40`): those four model stubs take `Association<Self, TTarget>` with a method type parameter, as the same `Relation` methods do; every existing argument still unifies and the Ruby is unchanged. A `private enum abstract` column type of an associated model failed both models with `Type not found : Grade`: Haxe writes a private type by its bare name, which no other module resolves, both in the nested criteria and in the `HasMany<T>` relation type. The criteria now refer to a private type through `haxe.macro.MacroType` by module and name (from the model source and from the built class), and `HasMany<T>` returns the relation type itself, so the criteria accept the private type and reject a plain `String`. | Executed | `fj0j.8`, `fj0j.39`, `fj0j.40` |
| RAILS-10 | P2 | The view-root walk is duplicated four times, uncached, and accepts any ancestor; two manifest implementations exist. Correction (2026-12-10): there were five copies; `StreamTarget.existing` had the fifth. The walk did not reach `/` itself, but every other parent when the class path was absolute. With a relative class path it never reached the working directory, so `Template.existing` failed in a generated app that compiles from its Rails root with `-cp src_haxe`. The substring manifest reader had already been replaced in `fj0j.4`, but the replacement checked only field types and accepted unsafe paths, repeated outputs, and bad checksums that the Ruby reader rejects. Now one cached resolver (`RailsViewRoots`) searches only the project and registers compile-server file dependencies, a file found only above the working directory is warning `RHX2015`, and both manifest readers run one set of shared cases. | Executed | `fj0j.9` |
| RAILS-11 / 12 | P3 | `adopt.rb` lacks unit tests; tooling robustness nits. | Read | `fj0j.10`, `fj0j.11` |
| PERF-9 | P2 | The routes manifest embeds absolute source paths. Correction (2026-12-09): positions were already relative to the compiler working directory; the absolute path leaked only when the route source lies outside that directory. Such positions are now relative to the class path that holds the file. | Executed | `fj0j.12` |

Clean results: no Devise, Pundit, or Sidekiq special cases in the compiler core;
no YAML, Marshal, or eval in `lib/hxruby`; `Template.existing`/`named` reject
traversal; the Ruby generators invoke subprocesses without a shell; dynamic
`${expr}` text and attributes are escaped by Rails `<%= %>`.

The unpushed commit `d388c6ed` (migration adoption dry-run, `haxe_ruby-zsf.6`)
is correct and fail-closed in every probe. Two small fixes are needed before it
lands (a mislabeled Haxe path in the report header, and a generated-side
rejection that reuses the source-rejection message); the rest is follow-up work
for `zsf.7` onward. Details are in the `zsf.6` notes. The commit now lives on
branch `feat/migration-adoption-dry-run`.

### Compile-time performance (epic `haxe_ruby-o91i`)

Stage attribution for a cold todoapp server build (about 6s quiet): 2.8s is Haxe
typing the compiler itself into the macro context, 0.5s is user-code typing,
3.6s is class compilation, and everything else (Rails analyses, printing,
writing) is under 0.6s.

| ID | Sev | Finding | Evidence | Bead |
| --- | --- | --- | --- | --- |
| PERF-1 | P1 | `ModuleTypeHelper.getCommonData` calls `Ref.get()` 33,465 times per todoapp build; each call re-encodes the type. A memoization prototype cut class compilation about 8x and the whole build about 2x, byte-identical on 8 workloads. | Executed | `o91i.1` |
| PERF-2 / ARCH-6 | P1 | `compileStringCall` lowers its receiver into an unused variable, so compile time doubles per chained call (16 calls: 21s; fixed: 3.9s). | Executed | `o91i.1` |
| PERF-3 | P2 | `haxe --wait` already works: warm rebuilds of 0.5-1.6s against 9-12s cold, byte-identical in 6 of 7 edit scenarios. | Executed | `o91i.3` |
| PERF-4 / SIB-4 | P1 | On a warm server a deleted type leaves stale output, and one body edit dropped about 50 requires from `run.rb`. `-D reflaxe.disallow_build_cache_check` fixed every tested case. | Executed | `o91i.2` |
| PERF-5 | P2 | Haxe 4.3.7 `--times` under-reports absolute seconds about 41.67x on Apple Silicon. | Executed | `o91i.5` |
| PERF-6 / PERF-7 | P3 | A fixed 2.8s cost per CI compile; global build macros run on every type. | Executed | `o91i.4`, `o91i.6` |

Update for PERF-4 / SIB-4 (2026-12-03): reproduced and fixed. The compiler now
turns off Reflaxe's partial generation by itself
(`RubyCompileServerPolicy`), so no user define is needed;
`npm run test:warm-server-parity` compares warm and fresh output. Two
additions to the finding: the defect does not show when one server alternates
between projects, because Haxe then types everything again; and the first run
of the gate found that the ownership manifest hashed character codes, so a
view with a non-ASCII character had a checksum that did not match its file.

Correction: the elixir exponential early-return-chain bug (46c495aa6) does
**not** reproduce here (chains up to 256 stayed near the floor).

### Generated Ruby runtime and std (epic `haxe_ruby-d4ue`)

| ID | Sev | Finding | Evidence | Bead |
| --- | --- | --- | --- | --- |
| RT-3 / RT-4 / RT-9 / SIB-3 | P1 | `charAt`/`charCodeAt`/`substr` walk the string from the start on every call (charAt loop: 6.8s at n=1e4). StringBuf lowers to `b = b + x`. EReg `split`/`map` are superlinear. `examples/rubyhx_cli` takes 58s on a 20KB file. | Executed (coordinator read `core.rb:142-199`) | `d4ue.1` |
| COR-12 / RT-6 / RT-2 | P0 | `split(" ")` uses Ruby's whitespace mode; `Math.pow(2,-1)` returns a Rational; values near 0/±1 are snapped; `Std.int(NaN)` raises; `Sys.*` used as a function value does nothing. | Executed | `d4ue.2` |
| RT-3 (non-ASCII) | P2 | Multibyte strings stay quadratic because Ruby's `String#[]` is O(n) on UTF-8. Update (2026-12-11): character loops `for (i in 0...s.length)` now lower to `each_char` (100k two-byte characters 1.6 s to 10 ms); other position reads stay quadratic (`d4ue.11`). | Executed | `d4ue.3`, `d4ue.11` |
| RT-10 / SIB-7 | P2 | Hot-path scaffolding: a block per loop iteration, `reflect_field` for typed fields, `push(...).length` in statement position. | Executed | `d4ue.4` |

Linear and healthy: Array push, index write, shift and unshift, StringMap, enum
construction and switch, throw/catch, Json, `indexOf`, `substring`, `split`,
sort, Bytes. Generated code runs under `--enable-frozen-string-literal`.

### Generated Ruby shape (epic `haxe_ruby-xq5l`)

| ID | Sev | Finding | Evidence | Bead |
| --- | --- | --- | --- | --- |
| ARCH-7 / RT-7 | P1 | Hello world emits 51 files and defines about 20 top-level constants (`Enum`, `Null`, `Type`, `Sys`, `Any`, `Haxe`, `Ruby`...). `::Ruby` is reserved in Ruby 4.0. A pre-existing `module Sys` makes loading fail. Update (2026-12-09): `-D reflaxe_ruby_namespace_root` and `-D reflaxe_ruby_prune_type_shells` fix this behind opt-in defines (v1.34.0, hello world 26 files and 1 top-level constant); the default switch needs a major release (`xq5l.17`). | Executed | `xq5l.1`, `xq5l.17` |
| RT-5 | P1 | The generated `module Math` redefines Ruby's core `Math` process-wide (`Math.log(8, 2)` raises). | Executed | `xq5l.2` |
| SH-1 | P2 | `__hx_name`/`__hx_fields` on every class. | Read | `xq5l.3` |
| RT-12 | P3 | The runtime copy is unversioned and duplicated by the gem; `data_define.rb` is dead. | Read | `xq5l.4` |

Refuted: Rails output does **not** pollute the namespace (the todoapp emits 33
files and no shells).

### Compiler architecture (epic `haxe_ruby-0yfx`)

The compiler is a single-pass `TypedExpr -> RubyAST -> printer` design. Core
expression lowering is mostly structural; the Rails half of `RubyCompiler.hx`
(14,483 lines, 778 functions) still builds Ruby as text through 117
print-and-re-embed sites. About 5,100 lines (migrations, routes, Rails
declarations) never call expression lowering, which makes them the cheapest
extraction targets. That is the opposite of the order in
`docs/ruby-compiler-rails-module-extraction.md`.

| ID | Sev | Finding | Bead |
| --- | --- | --- | --- |
| ARCH-8 | P2 | Extract by measured coupling, starting with migrations and routes. | `0yfx.1` |
| ARCH-10 | P2 | Add declaration AST nodes; validate once per file, read-only. Update (2026-12-11): partly done. The validator walked the tree through the rebuilding mapper, so every node was copied; `RubyASTChildren` now has a read-only walk with the same exhaustive switches, and the child tests check that both forms report the same children. The finding overstated the re-runs: each node was validated once, but each of the 204 print-reembed prints of a todoapp compile started its own pass. Those sites now queue their subtree (`printEmbeddedExpr`, `printEmbeddedStatements`) and the next file validation checks it, so a todoapp compile runs 9 passes and no file text exists before its content is validated. The validator was never a hotspot: `ast_validation` went from about 4 ms to 1 to 2 ms CPU of a 2.6 s cold compile. New nodes: `class << self`, `def self.name`, `attr_*`, `protected :name`, `include`/`prepend`/`extend`, `require`/`require_relative`, and `@name`; static methods, static variables, enum factories, the reflection methods, requires, and private-member accessors use them, and the ActiveStorage and ActionMailer attachment values are structural hashes and arrays. The inventory went from 265 to 208 sites (19 to 3 declaration sites). Output stayed byte-identical over the snapshot, example, differential, todoapp, and gate outputs. `self` already was a structural leaf and the compiler emits no op-assign; the remaining sites are listed in `docs/ruby-ast-and-semantic-lowering.md`. Update (2026-12-19): the concern `class_methods` block and the accessors of a `dynamic function` are structural, through a declaration block, a guarded return, and a runtime `define_singleton_method` node (208 to 206 sites, output byte-identical). The Math `-Float::INFINITY` value, the direct increment, and the three entry-file guards stay raw: each prints an operator without the parentheses that the printer always writes, so converting them changes generated output. | `0yfx.2`, `0yfx.8` |
| ARCH-6 (wider) | P2 | Replace the 40-matcher special-call chain with a dispatch table. Update (2026-12-10): done in `RubySpecialCalls`, a table keyed by the callee's owner path and field name that keeps the order of the old chain (29 matchers and a final `switch`). Output stayed byte-identical over the snapshot, example, differential, todoapp, and gate outputs. The String chain was already linear after `o91i.1`; the review missed one more exponential case. The Array matcher lowered its receiver before it checked the member name, and `compileExpr` offered every call to the chain twice, so a chain of calls that no matcher claims (`a.pop().pop()` on a nested Array) lowered its receiver 3^n times: 12 links took 179 s and now take 1.3 s. The new `array_call_chain` snapshot case guards it. Ordinary builds did not change measurably (todoapp 3.0 s against 2.9 s). | `0yfx.3` |
| ARCH-9 | P2 | Remove the template `__hx<N>` regex strip and the printed-`begin` peephole. Update (2026-12-10): confirmed and fixed. The template printer gave a function, an object literal, or a block to the ordinary compiler in whatever local-name scope that compiler had used last, so names grew from template to template (`quantity__hx5`), and a regex over the printed Ruby removed every `__hx<N>`. That merged real renames: an inline temporary that Haxe also calls `quantity` reassigned the closure parameter, and a closure local named like a partial local overwrote it (`limit` printed 600, not 3). The regex also rewrote string literals (`"draft__hx1"` became `"draft"`). The printed-`begin` matcher, and the typed `RubyIdentityCarrier` shape that runs first, accepted `{ var f = null; f = ...f...; f; }`, so a recursive local function lost its local and raised `NameError`. The same lowering ignored the template scope: `locals.limit` in a closure printed `HXRuby.reflect_field(locals, "limit")` (`NameError`), and a view-local helper argument printed its Haxe name. Now `RailsTemplateRubyScope` gives each such subtree a new scope with the template locals bound and the ERB names reserved, `locals.field` is the partial local, a helper argument read there is a compile error, the identity check rejects a box that its value reads, and the test-request path unwraps carriers on the typed AST. Existing snapshots stayed byte-identical. The `rails_std_support` case adds `inventory/_names`, which `verify.rb` renders against Haxe interpreter values, and `rails_literal_escaping` adds the helper-argument diagnostic. | `0yfx.4` |
| ARCH-11 | P3 | Replace eleven statics with a lowering context (warm builds were byte-identical, so this is not a live bug). | `0yfx.5` |
| ARCH-13 | P3 | Stale size numbers and guard ceilings. | `0yfx.6` |

Not adopted from elixir: a pass registry, topological ordering, and fact-gated
pass skipping. Ruby lowering has no transform passes to gate. Adopted:
differential testing, per-module facts driving requires and shell emission, and
a context object instead of statics.

### CI, tests, dependencies (epic `haxe_ruby-99t1`)

| ID | Sev | Finding | Bead |
| --- | --- | --- | --- |
| CI-1 | P0 | npm (handlebars, js-yaml, undici) and Ruby (46 advisories) audits fail on current lockfiles. Fixed in PR #55. | `99t1.1` |
| CI-2 | P1 | Literal version pins in `release-contracts-check.js` reject every Dependabot bump by design. | `99t1.2` |
| CI-3 | P2 | Dependabot disposition: #44/#51/#54 superseded by #55, #53 (json 3) breaks the app, the rest need pin updates. Correction (2026-12-09): the json 3 failure was in Rails, not in generated code. ActiveSupport before 8.1.4 gives `JSON.parse` a positional options hash, which json 3 rejects when Rails reads the session cookie; the reference app now runs json 3 on Rails 8.1.4.1. The work also found that json 3 rejects a duplicated key in `haxe.Json.parse`, which now keeps the Haxe last-value rule. | `99t1.3`, `99t1.11` |
| CI-4 | P1 | The todoapp negative battery (about 398s) runs nine times per workflow. | `99t1.4` |
| CI-5 | P2 | Haxe compile batteries run serially on three Ruby lines; a sharded graph targets 12-14 min against 44 min. | `99t1.8` |
| CI-6 | P1 | 58 scripts fall back to sibling-repo Reflaxe and swallow diagnostics. Reproduced: a broken vendored Reflaxe still passes locally. | `99t1.6` |
| CI-7 | P2 | Four Rails runtime passes run in no hosted lane. | `99t1.5` |
| CI-8 | P2 | The snapshot harness is serial and ignores unexpected extra files. | `99t1.7` |
| CI-9 | P2 | The two largest smokes are snapshot suites written as scripts. | `99t1.9` |
| SIB-9 | P3 | The audit lane has no high/critical policy or dated exceptions. | `99t1.10` |

Correction: braces GHSA-vfj7-8cjw-p6xm appeared in the October CI logs but is
not flagged for 3.0.3 today, so the elixir fork override is not needed here.

### Docs, plan, process (epics `haxe_ruby-z3lb`, `haxe_ruby-9rea`)

| ID | Sev | Finding | Bead |
| --- | --- | --- | --- |
| PLAN-1 | P1 | "Landing the Plane" required pushing `main`, and every `main` push can publish a release. Replaced in this change with branch and PR landing. | `z3lb.1` |
| PLAN-2 | P1 | Support-matrix date gates fail CI after Ruby 3.3 sunset (2027-03-31) and Node 22 end of life (2027-04-30); Rails 8.1 security support ends 2027-10-10. | `9rea.1`-`.3` |
| PLAN-3 / PLAN-4 | P1 | Every epic was closed; open beads hung under a closed task; roadmaps described the MVP. Replaced by `docs/plan.md`. | `z3lb.2`, `z3lb.7` |
| PLAN-5 | P2 | Docs promise follow-ups "behind tracked beads" that do not exist. | `z3lb.6`, `5ef1.6` |
| PLAN-6 / PLAN-8 | P2 | `AGENTS.md` is 63KB (RailsHx Direction is 50KB), and CI pins its prose through 507 expectations. Update (2026-12-10, PLAN-8): the release check had grown to 552 expectation call sites (770 run with loops), and 304 of those runs pinned wording in 38 docs. It now pins no `AGENTS.md`, prompt, or guide wording. It parses CI and Dependabot as YAML and compares docs that restate a version with `support_matrix.json`. It checks the shape of the release evidence record instead of 110 pinned values, and drops 36 checks that `support-matrix-check.js` or `release-workflow-check.js` already make. Sixteen prose pins remain, each with a reason: the sole distribution host, no registry publication, sidecar verification, the dependency-free gem, the vulnerability-report channel, and release authority. | `z3lb.3`, `z3lb.4` |
| PLAN-7 | P2 | Codex conventions (`$skill`, GPT Pro passes as acceptance criteria). Translated in this change. | `z3lb.1` |
| PLAN-9 | P3 | Prompts and review packets in the main docs tree; 18 docs not indexed; one broken anchor. | `z3lb.5` |

Product claims held up: 10 of 10 sampled README and compatibility claims match
the repository.

### Sibling inventory: what transfers

Applied or planned here, ranked by value over effort: the audit pins (SIB-9),
linear string runtime (SIB-3), the warm-server cache define (SIB-4), the
differential gate (SIB-1), memoized type data (SIB-6), the string index unit
decision (SIB-2), loop and field-access shapes (SIB-7), stage attribution
(SIB-11), sharded CI (SIB-10), and the watcher server lane.

Not applicable: elixir's pass-pipeline optimizations, its template-fact and
class-only warm paths (they presuppose a supported server lane), and Reflaxe
patches 8, 9 and 11 (server-only). Reflaxe lazy function fields, slash
sanitizing, the null-initializer guard, `TargetCodeInjection`, and
`ClassModifier` are already present here.

A Genes upgrade (SIB-8) is a deliberate migration, not a performance win: the
vendored copy is a modified 0.4.14, and current genes-ts compiles the client but
drops `async` from one method unless `genes.js.Async` is enabled
(`haxe_ruby-5ef1.7`).

## Pre-merge review, 2026-11-30

Before the review pull requests merged, each one had a second, independent
review (read-only, with probe programs run against `haxe --interp` and Ruby).
Findings that blocked a merge were fixed on the branch. The others are beads.

- **#57 compiler performance.** No blocker. The docs called `BaseType.meta` a
  live view. On Haxe 4.3 each `Ref.get()` copies the metadata list, so memo
  entries are snapshots and code inside the compile window must not change
  type-level metadata. Fixed in the docs; residual notes on `haxe_ruby-o91i.1`.
- **#59 Rails literal escaping.** Blocker, fixed on the branch. Regex literals
  in `@:validates` formats and `rx(...)` route constraints still interpolated
  `#{...}`, and a `\/` in a Haxe regex became a bare `/` that closed the Ruby
  literal. Hand-built markup could open an ERB tag through a `%` element name
  or two adjacent text nodes (`<` then `%=`). Open: statements still dropped
  on three template paths (`haxe_ruby-fj0j.13`) and entity text inside
  `<script>` and `<style>` (`haxe_ruby-fj0j.14`).
- **#62 differential lane.** Blocker, fixed on the branch. A fixture that ended
  in an uncaught exception matched when Ruby crashed with a different error.
  The lane now compares the uncaught message, and the affected fixture is listed
  under `haxe_ruby-jlqg.6`. Timeouts now stop the whole `haxe` process group
  (the lix shim kept the real compiler alive), and the release-contract check
  pins the differential gate. Open: large listed fixtures hide their other
  cases (`haxe_ruby-jlqg.26`).
- **#58 hermetic CI scripts.** No blocker. The async compile timeout had the
  same process-group defect; fixed on the branch. Leftovers in
  `haxe_ruby-99t1.12`.
- **#60 core wrong-code fixes and #61 null-safe concatenation.** No blocker.
  About 190 adversarial cases matched the interpreter. A write to a field of a
  null anonymous structure no longer raises (`haxe_ruby-jlqg.24`, a small
  regression), and a postfix increment as a switch-branch value is still wrong
  (`haxe_ruby-jlqg.25`, pre-existing).
- **#63 linear runtime strings.** No blocker and no regression in about 1,850
  checks. Strings with one non-BMP character keep the quadratic walk
  (`haxe_ruby-d4ue.3`); other std gaps are in `haxe_ruby-d4ue.5` and
  `haxe_ruby-jlqg.23`.

The pull requests were rebased into one linear stack so that each merge lands a
tree that CI tested. Together, #57 and #59 put `RubyCompiler.hx` two lines over
its decomposition ceiling; one helper was folded so the ceiling did not move.

## Reproduction material

The reviewers' fixtures, drivers, and measurements were produced in a session
scratch directory and are not tracked. Fixtures that matter are being promoted
into the repository: the differential lane (`haxe_ruby-jlqg.1`) ports the
minimal repros and the elixir corpus, and each fix carries its own regression
test.
