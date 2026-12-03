# hxruby

Ruby runtime support package for generated reflaxe.ruby output.

Responsibilities:

- `HxException`, the Ruby class behind `haxe.Exception`, and `HxValueException`, the carrier for Haxe throw-anything semantics.
- `Data.define` compatibility shim for Ruby versions older than 3.2.
- Core helpers for stringification, type names, and enum metadata.
- Future helpers for arrays, strings, hashes, dynamic access, reflection, bytes, JSON, and sys/io surfaces as they graduate from compiler-local snippets.

## Contract for hand-written Ruby callers

A Haxe `String` is immutable, so the runtime treats every Ruby `String` it
receives as a value that does not change. `HXRuby.string_units_match_characters?`
(in `core.rb`) remembers, for each String object of 256 bytes or more, whether
the string holds a character outside the Basic Multilingual Plane. The entry is
checked against the byte size only. If hand-written Ruby changes such a string
in place (`setbyte`, `[]=`, `replace`, `tr!`, and so on) and the byte size stays
the same, `charCodeAt`, `substr`, and the other UTF-16 offset helpers can use a
stale entry and return a wrong value.

Generated Haxe code cannot do this. In hand-written Ruby, pass a copy (`dup`)
to Haxe code, or do not mutate a string after Haxe code received it. A sound
check would have to scan the string again on each call, which is the cost the
cache removes from character loops.
