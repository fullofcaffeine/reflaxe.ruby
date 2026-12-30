# hxruby

Ruby runtime support package for generated reflaxe.ruby output.

Responsibilities:

- `HxException`, the Ruby class behind `haxe.Exception`, and `HxValueException`, the carrier for Haxe throw-anything semantics.
- `Data.define` compatibility shim for Ruby versions older than 3.2.
- Core helpers for stringification, type names, and enum metadata.
- Future helpers for arrays, strings, hashes, dynamic access, reflection, bytes, JSON, and sys/io surfaces as they graduate from compiler-local snippets.

## Licence

These files are [MIT](../../LICENSE-OUTPUT.md), because the compiler copies them
into your application. Keep the notice at the top of each file.

## Contract for hand-written Ruby callers

String positions and lengths count Unicode code points, the unit of Ruby
`String#length` and `String#[]` (`docs/string-index-units.md`). The string
helpers keep no state for a String, so hand-written Ruby may pass any String,
and may change it in place between calls. A binary String counts one position
for each byte.

## More than one copy in a process

Every compiled output and the `hxruby` gem carry their own copy of
`core.rb` and `hx_exception.rb`. The first statement of each file checks
which file defined the runtime that is in use (`HXRuby.stringify`,
`HxException.caught`). A copy with the same text stops there. A copy with
other text warns once, names both files, and replaces the runtime in use.
Keep those two methods, and keep that check the first statement of each
file: `RubyNamespaceRoot` leaves everything above the first `module` or
`class` line outside the namespace root. See "Two Outputs In One Process" in
`docs/getting-started.md`.
