# hxruby

Ruby runtime support package for generated reflaxe.ruby output.

Responsibilities:

- `HxException`, the Ruby class behind `haxe.Exception`, and `HxValueException`, the carrier for Haxe throw-anything semantics.
- `Data.define` compatibility shim for Ruby versions older than 3.2.
- Core helpers for stringification, type names, and enum metadata.
- Future helpers for arrays, strings, hashes, dynamic access, reflection, bytes, JSON, and sys/io surfaces as they graduate from compiler-local snippets.

## Contract for hand-written Ruby callers

String positions and lengths count Unicode code points, the unit of Ruby
`String#length` and `String#[]` (`docs/string-index-units.md`). The string
helpers keep no state for a String, so hand-written Ruby may pass any String,
and may change it in place between calls. A binary String counts one position
for each byte.
