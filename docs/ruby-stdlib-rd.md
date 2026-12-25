# Ruby Stdlib R&D Plan

This document turns the current stdlib/runtime audit into a staged plan for
RubyHx. It complements `docs/stdlib-ownership.md`,
`docs/ruby-stdlib-facades.md`, `docs/ruby-stdlib-coverage.md`,
`docs/gap-report-guidance.md`, and `docs/stdlib-inventory.json`.

## Goal

RubyHx should make Haxe-authored Ruby code feel typed and normal while emitting
Ruby that is as direct as possible. The runtime is allowed, but it should stay a
compact semantic layer, not a default wrapper around Ruby core APIs.

The working rule is:

- Emit direct Ruby when Ruby already has the same contract.
- Use `HXRuby` when Ruby's contract would drift from Haxe semantics.
- Keep Rails/Ruby library facades typed and target-shaped where that helps
  interop, but prefer Haxe's type system, macros, and diagnostics over stringly
  mirrors.
- Check compiler-special lowerings and std shell implementations together.
  They are two entry points to the same public std method.

Recent examples:

- `Math.exp` can lower to `::Math.exp` because Ruby preserves the needed
  behavior and emitting a generated `Math.exp` shell would shadow Ruby's module
  method.
- `Std.int` can lower to `to_i` for typed floats because Ruby truncates toward
  zero there.
- `Std.random(max)` can lower to `max <= 0 ? 0 : rand(max)`.
- `Std.parseInt` and `Std.parseFloat` must use compact `HXRuby` helpers because
  Haxe parses valid numeric prefixes while Ruby `Integer(...)` and `Float(...)`
  parse whole strings.
- Haxe string boundary rules (negative and out-of-range positions; the unit is
  the code point, see `docs/string-index-units.md`), enum/type reflection, Haxe
  array boundary
  behavior, stable `Std.string`, and Haxe math domain/NaN behavior remain real
  runtime-helper territory.

## Current Inventory

Tracked std/runtime ownership lives in `docs/stdlib-inventory.json` and is
validated by:

```bash
npm run test:stdlib-inventory
npm run test:gap-report
```

Current implemented domains:

- Core runtime: `runtime/hxruby/core.rb`, `HxException`, and `Data.define`
  compatibility.
- Haxe core std: `Std`, `Math`, `Type`, `Array`, `Lambda`, `Date`, `EReg`,
  `Reflect`, `StringTools`, `Sys`, `haxe.Json`, `haxe.ds.*`,
  `haxe.Int32`, `haxe.io.Bytes`/`FPHelper`, `haxe.rtti.*`, `haxe.zip.*`,
  `sys.FileSystem`, and `sys.io.File`.
- Ruby interop: `ruby.Symbol`, `ruby.Kernel`, `ruby.File`, `ruby.Json`,
  `ruby.Pathname`, `ruby.Dir`, `ruby.FileUtils`, `ruby.Tempfile`, `ruby.URI`,
  `ruby.URIValue`,
  `ruby.Prelude`, `ruby.Exception`, `ruby.StandardError`, `ruby.ArrayPacking`,
  `ruby.BinaryFormat`, `ruby.BinaryString`, `ruby.Zlib`, `NativeHash`, and
  `NativeIterator`.
- RailsHx and DeviseHx typed facades, macros, and generated runtime support.

Upstream unitstd coverage is curated in `test/upstream_unitstd/manifest.json`
and run with:

```bash
npm run test:unitstd-ruby
```

Enabled today: `Array`, `Date`, `DateTools`, `EReg`, `Float`, `IntIterator`,
`Lambda`, `List`, `Map`, `Math`, `String`, `StringBuf`, `StringTools`,
`haxe.DynamicAccess`, `haxe.EnumFlags`, `haxe.Int32`, `haxe.crypto.Base64`,
`haxe.crypto.Crc32`, `haxe.crypto.Hmac`, `haxe.crypto.Md5`,
`haxe.crypto.Sha1`, `haxe.crypto.Sha224`, `haxe.crypto.Sha256`,
`haxe.ds.BalancedTree`, `haxe.ds.EnumValueMap`, `haxe.ds.GenericStack`,
`haxe.ds.IntMap`, `haxe.ds.ObjectMap`, `haxe.ds.StringMap`,
`haxe.extern.EitherType`, `haxe.io.BytesBuffer`, `haxe.io.FPHelper`,
`haxe.io.Path`, `haxe.Log`, `haxe.Template`, `haxe.rtti.Rtti`, and `sys.io.File`
run directly. `Reflect`, `Std`, `Type`, `haxe.ds.Vector`,
`haxe.zip.Compress`, and `haxe.zip.Uncompress` run through adapted upstream
fixtures, and local focused fixtures cover adjacent semantic gaps such as
numeric parsing and arbitrary binary compression round trips.
`haxe.Json` has no direct unitstd spec, so `npm run test:json-parity` adapts the
authoritative broader-suite parser/writer cases and issue regressions while
locking in native Ruby JSON output plus the compact Haxe semantic adapter.
`sys.FileSystem` likewise has no direct unitstd spec; the provenance-backed
`npm run test:filesystem-parity` lane covers directories, paths, stat, errors,
binary streaming, seek/tell, and EOF behavior alongside `sys.io.File`.

Broader upstream candidate accounting lives in
`docs/ruby-stdlib-parity-audit.json` and
`docs/ruby-stdlib-parity-audit.md`, validated by:

```bash
npm run test:ruby-stdlib-parity-audit
```

Ruby-library domain coverage is separately packaged in
`lib/hxruby/stdlib_coverage.json` and validated by:

```bash
npm run test:ruby-stdlib-coverage
```

That catalog consumes the machine support matrix, distinguishes core,
standard-library, default-gem, bundled-gem, and platform-specific availability,
and accounts for every maintained `std/ruby` facade. It is curated domain
coverage, not a claim that RubyHx types the whole Ruby standard library.

## Coverage Tiers

Use these tiers when deciding what to implement next.

The long-term inventory should cover the Ruby core and standard-library surface
available across the supported Ruby versions, but implementation should advance
in coherent, tested domains rather than one generated dump. Build reusable
typed Ruby-native contracts first when practical, then let Haxe `_std`
implementations consume them only where their semantics match. The two public
surfaces remain distinct: `ruby.*` preserves Ruby behavior, while Haxe std
preserves Haxe behavior and adds an adapter for any mismatch. The complete
layering and generation rules live in `docs/ruby-stdlib-facades.md`.

### Tier 0: Haxe Semantics Needed By Existing Output

These are required for current examples, RailsHx, and shared Haxe domain code.

- `Std`, `Math`, strings, arrays, maps, enums, exceptions, and bytes.
- Runtime helpers are acceptable only where tests prove Ruby differs.
- Every helper should be covered by a runtime test, a generated-shape snapshot
  where relevant, and unitstd parity when an upstream fixture exists.

### Tier 1: Implemented Portable Std Surfaces Needing Broader Parity

These surfaces now have Ruby target implementations, but should get stronger
upstream or focused parity evidence before broad Ruby library expansion.

No current surface remains in this tier. Add one here when an implementation is
present but its upstream or focused semantic evidence is not yet sufficient.

For each surface, prefer a typed Haxe facade that emits direct Ruby when safe and
uses `HXRuby` only for stable Haxe semantics.

### Tier 2: Ruby Stdlib Typed Facades

These are Ruby-owned libraries Haxe authors should consume through typed externs
or small facades rather than raw `Dynamic`/`__ruby__`.

Suggested first domains:

- `File`, `Dir`, `Tempfile`, and `FileUtils`
- `JSON`
- `Time`, `Date`, and `DateTime`
- `URI`, `CGI`, `ERB::Util`
- `CSV`
- `Open3`/process helpers
- `Set`

`ruby.Pathname` is the first completed public facade in this tier. It maps
Haxe-idiomatic names to typed `Pathname` construction, composition,
decomposition, normalization, relative-path calculation, read-only filesystem
predicates, child enumeration, and bounded reads. Generated output requires
`pathname` and calls the native constant/receivers directly. Variadic Ruby
forwarders are intentionally excluded: chaining `join(...)`/`joinPath(...)`
keeps every argument typed without `Dynamic`, casts, raw Ruby, or a wrapper.

`ruby.Dir` is the next completed facade. It maps Haxe-idiomatic names to direct
core `Dir.*` calls for working-directory lookup/change, home lookup, entries,
children, one-pattern globbing, and directory predicates. It needs no require
or runtime adapter. The process-wide effect of `changeCurrent(...)` is explicit
in the API and documentation, while Ruby's block, keyword, encoding, and
multi-pattern forms remain excluded until they have distinct typed contracts.

`ruby.FileUtils` completes the first mutation-focused facade in this tier. It
requires `fileutils` and maps typed single-path copy, move, create, remove,
touch, comparison, and freshness operations to direct `FileUtils.*` calls.
Documented native path-list returns stay `Array<String>`; unstable copy/move
status values are hidden as `Void`. Recursive deletion uses
`remove_entry_secure` instead of normalizing Ruby's TOCTTOU-prone `rm_r`/`rm_rf`
shortcuts, and force/error-suppression behavior remains explicit.

`ruby.Tempfile` completes the first resource-lifecycle facade in this tier.
Its canonical `create*` methods use typed generic callbacks plus
`@:rubyBlockArg` to emit Ruby's recommended `Tempfile.create { ... }` form, so
Ruby closes and unlinks the file through its native `ensure`. The callback uses
a strengthened nominal `ruby.File` instance contract; `File.open(...)` no
longer returns `Dynamic`. Constructor-created `Tempfile` values remain
available with nullable paths and an explicit `closeAndUnlink()` obligation,
while GC-finalizer cleanup is documented as non-deterministic fallback only.

`ruby.URI` and `ruby.URIValue` are the first catalog-backed, RBS-reviewed
facade slice. They use direct `URI` module and `URI::Generic` receiver calls for
parsing, bounded joining, component codecs, nullable common components,
predicates, composition, normalization, and relative routing. The coverage
catalog pins the reviewed official `ruby/rbs` `v4.0.3` source hashes and records
which open, variadic, mutable, encoding-specific, and scheme-specific
signatures were omitted. The reusable strict RBS parser and canonical extern
renderer now exist, while URI remains reviewed curation rather than a claim
that every upstream signature can be generated safely.

`ruby.CSV` is the next catalog-backed facade slice. It keeps header-free rows
as `Array<Null<String>>`, exposes typed string-preserving parse/generate
keyword carriers, and lowers file iteration through `@:rubyBlockArg` to native
`CSV.foreach` blocks. Header tables, converters, open IO, encodings, arbitrary
field objects, and unchecked options remain omitted. The catalog records CSV's
Ruby 3.3 default-gem to Ruby 3.4/4.0 bundled-gem transition without turning
tested distribution availability into a minimal-Ruby guarantee.

`ruby.Open3` adds a capture-only, direct-exec process boundary with typed
stdout, stderr, and completed status. `ruby.Set<T>` adds the next generic
Ruby-semantic collection slice: typed membership and mutation, same-element
algebra and relations, explicit native blocks, precise changed-result
nullability, and Array conversion. It deliberately preserves Ruby `eql?`/`hash`
ownership and does not imitate a portable Haxe collection or accept open
Enumerable values.

`ruby.Time` and `ruby.Date` add the bounded native temporal slice. Core Time is
require-free and covers concrete construction, components, zones, epoch
conversion, formatting, and seconds arithmetic. Date emits `require "date"`
and covers civil construction, strict parsing, calendar/ISO-week components,
formatting, and integer date movement. Both retain Ruby's one-based month and
target semantics; the Haxe `Date` override remains a separate zero-based,
millisecond-epoch portability contract. Rational values, open Numeric
coercions, timezone databases, and calendar-reform controls remain outside the
core/civil slice. `ruby.TimeParsing` separately opts into the `time` default gem
for restricted ISO 8601 and explicit-format parsing while continuing to omit
heuristic `Time.parse`. Modern Rails named-zone behavior belongs to the
RailsHx-owned `RailsTime`, `TimeZone`, and `TimeWithZone` facades rather than
the Ruby stdlib catalog. Ruby `DateTime` remains a legacy interop concern, not
the canonical modern application API.

`ruby.Regexp` and `ruby.MatchData` add the require-free native pattern slice.
The public contract combines only the stable ignore-case, extended, and
multiline option bits, supports per-instance timeouts, distinguishes
side-effect-free `match?` predicates from native match-result creation, and
keeps captures, names, and character offsets precisely nullable. Arbitrary
option integers, encoding flags, byte/range APIs, unchecked capture names,
heterogeneous results, block overloads, class timeout mutation, and global
last-match state stay omitted. The Haxe-semantic `EReg` override remains
separate because it owns stateful accessors, global/non-global operations, and
Haxe replacement expansion; only exact native escaping and the internal typed
`MatchData` result are shared.

These should generally live under `std/ruby/**` and lower to Ruby library calls.
Do not copy Ruby stdlib behavior into HXRuby unless Haxe compatibility requires
an adapter. See `docs/ruby-stdlib-facades.md` for package naming, API shape,
require metadata, examples, and tests for typed Ruby stdlib facades.

### Tier 3: Optimizer And Hot-Path Lowering

These are not public profiles. They should be explicit optimizer/runtime defines
or ordinary compiler improvements.

- Direct receiver/module calls for proven-safe std methods.
- Fewer generated temps where Ruby expression shape can remain clear.
- Optional frozen string literal emission.
- YJIT-friendly call shapes once measured.

Do not add a public `metal` profile for this work.

## Runtime Helper Policy

Before adding or keeping an `HXRuby` helper, answer these questions in code,
tests, or the bead:

- What Ruby-native expression was considered?
- Which Haxe behavior would drift?
- Is the helper needed in both `ruby_first` and `portable`, or only because of a
  portable contract?
- Does a compiler-special lowering also exist?
- Which test proves the helper is semantic and not just a wrapper?

Preferred outcomes:

| Case | Lowering |
| --- | --- |
| Ruby has the same behavior | Direct Ruby call |
| Ruby differs only for known typed subcases | Direct Ruby for proven subcase, helper for the gap |
| Ruby differs for the public Haxe method | `HXRuby` semantic helper |
| Ruby library interop | Typed `ruby.*` extern/facade |
| Rails/gem interop | Typed RailsHx/gem-layer facade or generated extern |

### Array/Lambda/Map Helper Audit

Current Array/Lambda/Map lowering follows the same rule: emit direct Ruby when
the receiver API is behavior-preserving, and keep helpers only where Haxe
semantics need an adapter.

- `Array.concat` lowers directly to Ruby `+`: both return a new array without
  mutating the receiver.
- `Array.contains` lowers directly to Ruby `include?`: both use equality
  comparison for membership.
- `Array.copy` lowers directly to Ruby `dup`: both produce a shallow copy.
- `Array.join` lowers directly in `ruby_first`, but remains a helper in
  `portable` because Haxe stringification of elements is stricter than Ruby's
  default `to_s`.
- `Array.slice`, `splice`, `insert`, `remove`, `indexOf`, `lastIndexOf`,
  `resize`, and `sort` stay on `HXRuby` helpers because they encode Haxe
  boundary normalization, return values, mutation contracts, or comparator
  calling shape.
- `Array.map` and `Array.filter` no longer use runtime helpers. Statically typed
  calls may be normalized to direct loops by the Haxe frontend; calls that
  reach the Ruby backend emit native `map`/`select`. Tail-safe inline callbacks
  become Ruby blocks, while stored callbacks and inline callbacks with non-tail
  Haxe `return` use strict lambdas passed with `&`. The provenance-locked
  upstream Dynamic Array fixture owns the direct backend path without making
  `Dynamic` part of new app-facing code.
- `Lambda` methods are plain Haxe loops today. Their generated Ruby should
  benefit from safe Array direct lowerings, but the public `Lambda` API should
  not be rewritten into Ruby `Enumerable` shortcuts until nullability,
  Iterable/Iterator shape, and callback return semantics are proven.
- `haxe.ds.*Map` currently uses typed `ruby.NativeHash`, not `HXRuby`.
  `StringMap` and `IntMap` use normal Ruby `Hash`; `ObjectMap` uses an identity
  hash so same-shape object keys do not collapse. Native Hash construction and
  writes inline to `{}`/`{}.compare_by_identity` and `hash[key] = value`, which
  also lets upstream static map literals initialize before later generated files
  load. Dedicated upstream fixtures now prove lookup, mutation, removal, clear,
  ordinary/key-value iteration, and IMap unification. Keep this direct Ruby
  backend unless another Haxe key-identity or iteration-order gap requires a
  documented helper.
- `haxe.ds.EnumValueMap` stays on the upstream `BalancedTree` implementation.
  Generated enum indices plus recursive enum/array parameter comparison already
  satisfy value-key semantics on Ruby, so a native Hash override would add key
  canonicalization risk without improving the contract.
- `haxe.ds.Vector` stays on the upstream Array-backed implementation and values
  remain normal Ruby arrays. The portable constructor uses an internal untyped
  `array.length = size`, which Ruby lacks; compiler lowering routes only that
  typed Array-length assignment through the existing Haxe `Array.resize`
  semantic helper. Vector equality uses Ruby `equal?`, preserving Haxe identity
  instead of Ruby Array structural equality. The adapted fixture changes only
  neutral-value target guards because Reflaxe's typing host defines `static`
  while generated Ruby is dynamic; all behavioral assertions remain upstream.
- `haxe.zip.Compress` and `haxe.zip.Uncompress` use Ruby's standard `zlib`
  library because upstream Haxe provides no portable compressor and only a
  one-shot portable inflater. Typed `ruby.ArrayPacking` and `ruby.Zlib` extern
  contracts keep the boundary free of `Dynamic` and raw Ruby injection while
  generated output remains direct `Array#pack` plus `Zlib::Deflate/Inflate`.
- `Float` uses Ruby's native IEEE-754 behavior directly, but focused bit tests
  remain important because ordinary equality cannot distinguish positive and
  negative zero and NaN cannot equal itself. `haxe.io.FPHelper` therefore uses
  typed `ruby.BinaryFormat`, `ruby.ArrayPacking`, and `ruby.BinaryString`
  contracts to reinterpret exact bits with normal Ruby `pack`, `byteslice`, and
  `unpack1` calls. The nominal format directives keep each operation's result
  type aligned without `Dynamic`, casts, raw Ruby injection, or a wrapper
  runtime.
- `haxe.Int32` needs compiler lowering even though its generated representation
  remains an ordinary Ruby `Integer`. Ruby integers grow to arbitrary precision;
  Haxe Int32 arithmetic instead wraps into the signed two's-complement range.
  RubyHx applies centered modulo only at typed Int32 result boundaries and masks
  shift counts to their low five bits. This preserves Haxe overflow and shift
  behavior without boxing every value or changing normal Haxe `Int` arithmetic,
  while avoiding repeated clamps around producers that are already typed and
  normalized as Int32.

## Testing Policy

Every std/runtime change should choose the smallest useful gate set:

- `npm run test:runtime-minitest` for `runtime/hxruby/**`.
- `npm run test:unitstd-ruby` for Haxe std semantics.
- `npm run test:ruby-stdlib-parity-audit` when changing upstream stdlib
  candidate accounting or the unitstd manifest.
- `npm run test:ruby-stdlib-coverage` when changing Ruby facade ownership,
  distribution classifications, supported branches, or catalog evidence.
- `UPDATE_SNAPSHOTS=1 npm run test:snapshots && npm run test:snapshots` for
  generated Ruby shape changes.
- `npm run test:stdlib-mvp` for broad std smoke coverage.
- `npm run test:m1` / `npm run test:m2` for compiler matrix smoke.
- `npm run test:rails-integration` when generated Rails output or Rails runtime
  requires change.
- `npm run test:stdlib-inventory && npm run test:gap-report` when inventory or
  docs change.
- `npm run public:precommit` and relevant CI checks before declaring done.

CI must be green before moving to another feature slice.

## Ruby Version Policy

RubyHx currently validates against the repository compatibility matrix and CI
Ruby jobs. Stdlib APIs should avoid relying on behavior that is only available
in a single Ruby minor unless the compatibility matrix is updated and the docs
say so.

For Ruby stdlib facades:

- Prefer APIs available across supported Ruby versions.
- If a newer Ruby API is useful, add a compatibility shim in `HXRuby` only when
  the shim is genuinely shared and tested.
- Keep runtime shims namespaced; do not patch Ruby core classes by default.
- Snapshot generated require paths when a facade introduces a new Ruby stdlib
  dependency.

## Follow-Up Work

Create work from `docs/ruby-stdlib-parity-audit.json` in small slices. Item 1
is done. Items 2 and 3 have no bead yet; file each slice under the runtime and
std epic `haxe_ruby-d4ue` when it is scheduled:

1. `haxe_ruby-hjm` owns the broad versioned Ruby
   core/stdlib/default-gem coverage inventory and deterministic RBS-to-Haxe
   contract pipeline. The first curated inventory, reviewed URI, CSV,
   capture-only Open3, generic Ruby-semantic Set, native Time/Date facades, and
   strict require-backed Time parsing, plus the strict precise-or-omitted
   generator foundation, are complete. The catalog epic is closed, and the
   bounded native Regexp/MatchData slice shipped in `haxe_ruby-roy7` (closed).
   Broader RBS shapes are tracked in `haxe_ruby-5ef1.44`; each later library facade is
   separate work under item 2. Generated contracts remain conservative,
   reviewed, compiled, and runtime-tested.
2. Add later Ruby stdlib facades separately under `std/ruby/**` as bounded
   library domains with their own evidence.
3. Audit existing `_std` raw-native seams and replace them with shared typed
   Ruby contracts where reuse improves safety without changing generated Ruby
   or Haxe semantics.

## Non-Goals

- No broad runtime rewrite.
- No public `metal` profile.
- No hidden compiler globals for Ruby convenience names.
- No Rails-only assumptions in the pure Ruby std/runtime layer.
- No LLM-generated stdlib contracts without deterministic parsing, compilation,
  tests, and review markers.
