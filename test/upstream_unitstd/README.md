# Upstream Haxe `unitstd` Runtime Specs

This directory contains a curated, checked-in subset of Haxe upstream
`tests/unit/src/unitstd/**/*.unit.hx` specs for the Ruby target.

Why this exists:

- Snapshot tests validate generated Ruby shape.
- These specs validate Ruby runtime behavior against Haxe's stdlib contract.
- CI must be deterministic, so it cannot depend on a sibling Haxe checkout.

Source provenance:

- Upstream source: Haxe 4.3.7 `tests/unit/src/unitstd` at commit
  `e0b355c6be312c1b17382603f018cf52522ec651`.
- Haxe standard library/tests are distributed under the Haxe Foundation MIT
  license; see the upstream `extra/LICENSE.txt`.
- `manifest.json` records exact upstream/local SHA-256 values and inventories
  all 67 official files. The bounded Ruby lane has 44 active files and 23
  explicitly inactive files; inactive is not a pass.
- One active fixture is byte-identical. Thirty-four are formatter-only
  adaptations, and nine Ruby-lane adaptations have reasons, owners, and minimal
  patches under `adaptations/`. Adapted evidence is never counted as
  unmodified official coverage.
- `active-assertions.json` locks 2,264 assertion identities found after
  registration, macro expansion, and Ruby emission. It detects assertions that
  silently stop executing, but the Ruby run, not this inventory, owns behavior.

Coverage policy:

- `manifest.json` tracks high-leverage stdlib surfaces and whether an upstream
  fixture is enabled, adapted, skipped for Ruby triage, unsupported, or absent.
- Enabled fixtures compile through haxe.ruby and run as plain Ruby via
  `npm run test:unitstd-ruby`.
- Non-enabled entries must explain whether no upstream spec exists, the spec is
  unsupported for this target, or target-specific triage is still required.

Current upstream runtime fixtures:

- Enabled: `Array`, `Date`, `DateTools`, `EReg`, `EvaluationOrder`, `Float`, `IntIterator`,
  `Lambda`, `List`, `Map`, `Math`,
  `haxe.DynamicAccess`, `haxe.EnumFlags`, `haxe.Int32`, `haxe.crypto.Base64`,
  `haxe.crypto.Crc32`, `haxe.crypto.Hmac`, `haxe.crypto.Md5`,
  `haxe.crypto.Sha1`, `haxe.crypto.Sha224`, `haxe.crypto.Sha256`,
  `haxe.ds.BalancedTree`, `haxe.ds.EnumValueMap`, `haxe.ds.GenericStack`,
  `haxe.ds.IntMap`, `haxe.ds.ObjectMap`, `haxe.ds.StringMap`,
  `haxe.extern.EitherType`, `haxe.io.BytesBuffer`, `haxe.io.FPHelper`,
  `haxe.io.Path`, `haxe.Log`, `haxe.Template`, `haxe.rtti.Rtti`, `sys.io.File`.
- Adapted: `Reflect`, `Std`, `String`, `StringBuf`, `StringTools`, `Type`,
  `haxe.ds.Vector`, `haxe.zip.Compress`, and `haxe.zip.Uncompress`. `String`,
  `StringBuf`, and `StringTools` only exclude Ruby from three upstream
  `#if utf16` branches: Haxe defines `utf16` for every custom target, but
  String positions on Ruby count code points (`docs/string-index-units.md`),
  so the lane runs the upstream non-UTF-16 assertions unchanged. The ZIP fixtures only extend upstream target guards to
  Ruby; all exact-byte and one-shot `execute` assertions remain unchanged.
  `Reflect` and `Type` add lexical blocks around upstream sections whose locals
  collide when expanded into one method; `Type` also uses upstream-package
  helpers and explicit Dynamic parameter arrays. `Std` avoids similar
  macro-expansion collisions and ignores upstream `unspec(...)` markers; all
  retain the assertions owned by this lane.
- `EvaluationOrder` is compiler-conformance evidence rather than a stdlib API
  claim. Its unchanged upstream expectations execute on MRI and cover
  left-to-right evaluation, short-circuiting, indexing, nested calls, and
  callable fields read from a `Dynamic` anonymous object. A focused generated-
  shape check keeps the latter on reflective Hash lookup instead of direct Ruby
  method dispatch.
- No direct unitstd spec: `haxe.Json` is covered separately by the
  provenance-backed `npm run test:json-parity` broader-suite lane;
  `sys.FileSystem` is covered by `npm run test:filesystem-parity`.
- `Map` is enabled directly. RubyHx backs `StringMap` and `IntMap` with normal
  Ruby `Hash`, and backs `ObjectMap` with `Hash#compare_by_identity` so object
  keys keep Haxe identity semantics while preserving Ruby insertion order.

`haxe.ds.StringMap`, `haxe.ds.IntMap`, and `haxe.ds.ObjectMap` are also enabled
through their dedicated upstream fixtures. They prove lookup, mutation,
removal, clear, value/key/key-value iteration, and IMap unification. Generated
normal and identity Hash construction plus writes remain direct `{}`,
`{}.compare_by_identity`, and `hash[key] = value` Ruby syntax.

`haxe.ds.EnumValueMap` is enabled directly over upstream `BalancedTree` and
generated enum metadata. Its recursive enum/array parameter cases prove that
value-equivalent constructors resolve to the same key without a Ruby override.

`haxe.ds.Vector` is adapted only to exclude Ruby from the fixture's `static`
neutral-value guards: Reflaxe types through a static host, while generated Ruby
is dynamic and native arrays correctly start with `nil`. Every upstream length,
access, data/copy, overlap-safe blit, fill, iteration, join, map, sort, and
identity assertion is unchanged. The compiler maps the portable internal
`array.length = size` operation to the existing resize semantic helper and maps
Vector equality to Ruby `equal?`; values remain native arrays rather than boxed
Vector objects.

`Date` is enabled directly. The Ruby lane models Haxe `Date` as a small wrapper
around Ruby `Time`: local constructors and component getters use local time,
UTC getters use `getutc`, `getTimezoneOffset()` follows the JavaScript/Haxe
minute offset sign, and `Date.fromString()` accepts the exact upstream Haxe
date-time, date-only, and UTC time-only shapes through generated Ruby.

`DateTools` is enabled directly. It proves upstream fallback over the Ruby-owned
`Date` surface for month-day, seconds, and delta helpers.

`haxe.Json` is tracked as `no-upstream-spec` because its authoritative cases
live in the broader Haxe unit suite instead of `unitstd`. The dedicated Ruby
lane adapts `TestJson`, Issue4592, and Issue11560 to cover scalar and structured
round trips, Unicode escapes, invalid-input throws, non-finite numbers,
replacer traversal, pretty printing, and generated-class fields while checking
that Ruby's native JSON library remains the final parser and encoder.

`sys.io.File` is enabled directly. It covers write, overwrite, append, update,
seek, and create-on-update behavior through direct Ruby `File`/`IO` calls.
`sys.FileSystem` has no direct unitstd fixture, so the provenance-backed broader
filesystem lane covers its upstream path, directory, stat, rename, deletion,
and native-error behavior alongside binary and EOF cases for the typed
`FileInput`/`FileOutput` carriers.

`haxe.rtti.Rtti` is enabled directly. The upstream fixture parses compiler-
generated `@:rtti` XML through the unchanged upstream `Rtti`, `CType`, and
`XmlParser` implementation, checking static and instance fields, rights,
function types, inheritance, and overrides. Its focused Ruby shape assertions
also lock in typed enum-abstract static initialization, absolute `::Xml`
resolution across the root-class/`haxe.xml` package collision, and direct Hash
construction/writes for XML parser static maps.

`haxe.zip.Compress` and `haxe.zip.Uncompress` are adapted only to activate the
upstream runtime and PHP one-shot assertions for Ruby. RubyHx owns compact Haxe
std overrides backed by typed `ruby.ArrayPacking` and `ruby.Zlib` contracts, so
generated code is ordinary `require "zlib"`, `Array#pack`, and
`Zlib::Deflate/Inflate` rather than a wrapper runtime. Focused assertions add
arbitrary binary-byte round trips and invalid compressed-input behavior, and
the entire boundary remains free of `Dynamic` and raw Ruby injection.

`Float`, `haxe.Int32`, and `haxe.io.FPHelper` are enabled directly. Float uses
Ruby's native IEEE-754 behavior; focused bit assertions are still necessary to
distinguish negative zero and prove infinity/NaN round trips. Int32 cannot rely
on native Ruby Integer overflow because Ruby integers are arbitrary precision,
so the compiler normalizes only typed Int32 results into the signed 32-bit range
and masks shift counts to five bits. The output remains ordinary Ruby Integer
arithmetic instead of a boxed compatibility runtime. FPHelper uses typed
`ruby.BinaryFormat`, `ruby.ArrayPacking`, and `ruby.BinaryString` contracts to
emit direct `pack`, `byteslice`, and `unpack1` bit reinterpretation without
`Dynamic`, casts, or raw Ruby injection.

`haxe.io.Path` is enabled directly. It proves the portable Haxe path parser,
formatter, joiner, and normalizer can fall through unchanged on Ruby while
remaining separate from any Ruby-native `Pathname` facade.

`haxe.crypto.Base64` is enabled directly. It proves the portable Haxe Base64
implementation can execute over RubyHx `Bytes` for padded and unpadded standard
and URL-safe encode/decode behavior. Ruby `Base64` remains a separate facade or
optimization concern.

`haxe.crypto.Crc32` is enabled directly. It proves the portable Haxe Crc32
implementation can execute over RubyHx `Bytes`; Ruby `Zlib.crc32` remains a
separate facade or optimization concern.

`haxe.crypto.Hmac` is enabled directly. It proves the portable Haxe Hmac
implementation can execute over RubyHx `Bytes` and the already-covered
MD5/SHA-1/SHA-256 implementations; Ruby `OpenSSL::HMAC` remains a separate
facade or optimization concern.

`haxe.ds.GenericStack` is enabled directly. It proves the portable Haxe linked
stack implementation can fall through unchanged on Ruby, including null values,
LIFO order, and removal behavior.

`haxe.ds.BalancedTree` is enabled directly. It proves the portable ordered tree
map implementation can fall through unchanged on Ruby, including integer and
string key ordering, ordered values, copy isolation, removal, key-value
iteration, and clear semantics. It also guards Haxe default argument lowering
through the upstream tree node height default.

`haxe.extern.EitherType` is enabled directly. It proves the type-system surface
needs no Ruby-owned runtime override for this lane: accepted Int/String
assignments compile and run, while invalid Bool/Float assignments are rejected
at compile time through the unitstd `HelperMacros.typeError` shim.

`haxe.Log` is enabled directly. It proves upstream fallback over compiler-owned
dynamic-method lowering: `trace` can be replaced and restored, receives the
fixture's injected `haxe.PosInfos`, and raises when rebound to null without a
Ruby-specific Log override. Its upstream whitespace is preserved verbatim and
excluded from repo formatting because the spec intentionally asserts the source
line number injected into `trace`.

`Reflect` is adapted with lexical section blocks while retaining upstream field,
property, method, compare, copy, delete, object, and enum-value assertions. It
proves Haxe-owned camelCase names map to generated Ruby members without changing
open anonymous-object/Hash keys, Strings retain Haxe object classification, and
optional enum constructor payloads default to null in generated Ruby.

`Type` is adapted with lexical section blocks, upstream-package helper types,
and explicit `Array<Dynamic>` expectations for enum parameters. It retains the
upstream class/enum lookup, naming, superclass, construction, field-list,
equality, parameter, index, and `allEnums` assertions. It proves generated Haxe
classes retain compact source-name metadata, inherited instance fields remain
discoverable without leaking Ruby/Object methods, and target-referenced
`haxe.macro` enums are emitted for runtime reflection.

`haxe.Template` is enabled directly. It proves the portable Haxe template
parser/executor can fall through unchanged on Ruby, including context lookup,
globals, nested macro callbacks, and string output. This is separate from
RailsHx HHX and ActionView template authoring.

`haxe.DynamicAccess` is enabled directly. It proves the portable Haxe
dynamic-access abstraction can fall through unchanged on Ruby for
exists/get/set/bracket access, anonymous-object conversion, key iteration, value
iteration, key-value iteration, and removal without expanding the public Dynamic
surface beyond this contained std boundary.

`haxe.EnumFlags` is enabled directly. It proves the portable Haxe enum-flag
helper can fall through unchanged on Ruby over enum constructor indexes and
integer bit masks, including the 31st-bit flag case.

`haxe.crypto.Md5` is enabled directly. It proves the portable Haxe digest
implementation can execute over RubyHx `Bytes`; Ruby `Digest` remains a
separate facade or optimization concern.

`haxe.crypto.Sha1` is enabled directly. It proves the portable Haxe SHA-1
implementation can execute over RubyHx `Bytes` and the Ruby compiler's
Haxe-compatible 32-bit integer lowering.

`haxe.crypto.Sha224` is enabled directly. It proves the portable Haxe SHA-224
implementation can execute over RubyHx `Bytes` and the Ruby compiler's
Haxe-compatible 32-bit integer lowering.

`haxe.crypto.Sha256` is enabled directly. It proves the portable Haxe SHA-256
implementation can execute over RubyHx `Bytes` and the Ruby compiler's
Haxe-compatible 32-bit integer lowering.

`EReg` is enabled directly. The Ruby lane wraps Ruby `Regexp` while preserving
Haxe stateful match accessors, non-global versus global split/replace/map
behavior, `$1`/`$$` replacement expansion, capture-group access, `matchSub`
offsets, and `EReg.escape()`.

`Lambda` is enabled directly. It exercises the Ruby-first iterator bridge:
generated `.iterator()` calls use a compact runtime helper that delegates to
Haxe iterators when present and wraps native Ruby arrays otherwise. The local
fixture adapter also makes array-literal comparisons explicit structural
assertions so compiler equality can keep Haxe's array identity semantics.

`List` is enabled directly. It proves the upstream linked-list implementation
can fall through unchanged on Ruby, covering mutation, string/join behavior,
map/filter, and key/value iteration.

`Array` is enabled directly in the portable unitstd lane. It locks in Haxe array
mutation, slicing/splicing, sorting with method references, dynamic array calls,
anonymous-object field reads in array callbacks, sparse resize contents, and
key/value iteration while keeping normal generated `Array ==` as identity. Its
provenance-locked Dynamic map/filter chain also owns the backend path that now
emits native Ruby `select`/`map` blocks; CI rejects the removed
`array_filter`/`array_map` semantic helpers without adding a new Dynamic seam to
RubyHx application code.

`Map` is enabled directly in the portable unitstd lane. It exercises
`StringMap`, `IntMap`, hash-code object keys, plain object identity keys, map
literals, `[]` map access, copying, removal, and `KeyValueIterable` unification
through Ruby's native hash-backed map implementation.

The first lane is intentionally narrow. It proves the harness, provenance, sync
workflow, and runtime execution shape without pretending broad Ruby stdlib parity
is already complete. Expand the lane fixture-by-fixture as Ruby std support
hardens.

Use `docs/ruby-stdlib-parity-audit.json` and
`docs/ruby-stdlib-parity-audit.md` to choose the next fixture. The audit
separates covered surfaces, upstream fallback candidates, Ruby override
candidates, and unsupported target-specific fixtures so fixture promotion stays
deliberate.

`npm run test:unitstd-provenance` is the focused static contract.
`npm run test:unitstd-ruby` is the official-source -> custom backend -> MRI
tracer bullet and fails if provenance or active identities drift.

`scripts/sync-upstream-unitstd-specs.sh` compares the exact pinned Haxe checkout
and writes `test/.generated/upstream-unitstd-review.json`. It is deliberately
review-only and never overwrites or blesses local fixtures. After an intentional
reviewed baseline/adaptation update, run the runtime lane and explicitly refresh
the ledger with:

```bash
node scripts/ci/unitstd-provenance-check.js --write --reference <haxe-root>
```
