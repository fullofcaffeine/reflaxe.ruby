# Ruby Stdlib Parity Audit

This audit is the planning ledger for upstream Haxe stdlib parity on the Ruby
target. It does not claim that the full Haxe stdlib is complete. It records
which surfaces are already covered, which should fall through to upstream Haxe
stdlib source, which need Ruby-owned semantics, and which fixtures are outside
the current Ruby runtime contract.

The canonical machine-readable ledger is
`docs/ruby-stdlib-parity-audit.json`. Validate it with:

```bash
npm run test:ruby-stdlib-parity-audit
```

The guard checks that:

- every `test/upstream_unitstd/manifest.json` module appears in the audit;
- enabled/adapted manifest entries keep matching source and status metadata;
- every upstream unitstd fixture in the local reference checkout appears in the
  audit when `../haxe.compilerdev.reference` or `HAXE_RUBY_UNITSTD_REFERENCE`
  is available;
- covered Ruby overrides name the owning std/runtime surface.

## Classification Buckets

| Classification | Count | Meaning |
| --- | ---: | --- |
| `covered-ruby-override` | 23 | Ruby owns the override, lowering, or runtime seam and current tests have direct evidence. |
| `covered-upstream-fallback` | 24 | The Ruby lane covers the surface while using upstream Haxe std source, sometimes over lower-level Ruby-owned dependencies. |
| `upstream-fallback-candidate` | 1 | No Ruby override is indicated yet. Add a fixture or smoke before promoting to covered. |
| `ruby-override-needed` | 18 | Ruby-owned lowering, runtime support, or `std/ruby/_std` replacement is needed or already exists but lacks upstream parity accounting. |
| `unsupported-target-specific` | 6 | The fixture is not a Ruby runtime parity surface or is outside the current target contract. |

Unitstd status today:

| Status | Count |
| --- | ---: |
| `enabled` | 38 |
| `adapted` | 6 |
| `no-upstream-spec` | 3 |
| `not-tracked` | 25 |

## Reading The Buckets

`covered-*` means the current repository has parity evidence for that surface.
For example, `Array`, `Date`, `EReg`, `Float`, `haxe.Int32`, `haxe.Json`,
`haxe.ds.IntMap`, `haxe.ds.ObjectMap`, `haxe.ds.StringMap`,
`haxe.io.FPHelper`, `Lambda`, `Map`, `Math`, `Reflect`, `Std`, `StringBuf`,
`StringTools`,
`Type`, `haxe.zip.Compress`, `haxe.zip.Uncompress`, `sys.FileSystem`, and
`sys.io.File` are Ruby-owned or compiler-lowered surfaces with upstream or
provenance-backed broader-suite coverage. `DateTools`,
`EvaluationOrder`, `IntIterator`, `List`, `String`,
`haxe.crypto.Base64`, `haxe.crypto.Crc32`, `haxe.crypto.Hmac`,
`haxe.DynamicAccess`, `haxe.crypto.Md5`, `haxe.crypto.Sha1`,
`haxe.crypto.Sha224`, `haxe.EnumFlags`, `haxe.Template`,
`haxe.crypto.Sha256`, `haxe.ds.BalancedTree`, `haxe.ds.EnumValueMap`,
`haxe.ds.GenericStack`, `haxe.ds.Vector`, `haxe.extern.EitherType`, `haxe.Log`,
`haxe.io.BytesBuffer`, `haxe.io.Path`, and `haxe.rtti.Rtti` are covered while
falling through to upstream Haxe source or using upstream source over
lower-level Ruby-owned primitives.

`EvaluationOrder` is carried in this ledger because the official fixture is
part of the pinned unitstd inventory, but its green result belongs to the
compiler-conformance scorecard rather than a Ruby stdlib API claim. It executes
the upstream side-effect expectations on MRI and has a focused generated-shape
lock for callable fields reached through `Dynamic` anonymous objects.

`upstream-fallback-candidate` is deliberately conservative. It means the next
move should be to compile and run the upstream fixture before adding a Ruby
override. It does not mean parity has already been proven.

`ruby-override-needed` tracks unimplemented or deferred semantic surfaces where
Ruby behavior cannot be assumed to match Haxe, such as atomics, typed arrays,
weak maps, Unicode iterators, and fixed-width typed-array behavior.

`unsupported-target-specific` keeps disabled network fixtures, macro/eval
fixtures, and parser/language fixtures out of Ruby runtime parity accounting
until a separate target contract exists.

## Next Slices

Prefer these small follow-up slices over broad stdlib rewrites:

1. Grow Ruby-native facades separately under `std/ruby/**` through bounded
   catalog slices. URI, CSV, Open3, Set, Time, and Date now have focused
   contracts; none substitutes for Haxe std parity unless Haxe semantics can
   consume it without changing behavior or generated output. No bead tracks
   the next slice yet; file it under `haxe_ruby-d4ue` when it is scheduled.

## Policy

Do not copy upstream Haxe std modules into this repo only to reduce the audit
gap. If upstream source compiles and behaves correctly on Ruby, use upstream
fallback and record the fixture evidence. Add Ruby overrides only when the target
owns a real semantic gap, direct Ruby output shape, or deterministic runtime
contract.
