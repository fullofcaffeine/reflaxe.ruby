# Ruby Extension Interop Example

This example shows how Haxe types Ruby's `include`, `extend` and monkey
patches. It starts with existing Ruby code that Haxe only describes, and ends
with modules and classes that Haxe owns.

## The Mistake It Prevents

A call to a mixed-in or patched method that the receiver does not have.

In plain Ruby, that is a `NoMethodError` when the line runs.

Try it: in `main`, change `legacy.slug()` to `legacy.slugg()`. The compile
fails:

<!-- error: mixin-method-typo -->
```text
LegacyPost has no field slugg (Suggestion: slug)
```

## Scenarios

`Main.hx` numbers its scenarios 1 to 11 in comments.

1. `SluggableInstance`: a typed contract for an existing Ruby module that adds
   instance methods (`include Sluggable`).
2. `SlugSearchClassMethods`: a typed contract for an existing Ruby module that
   adds class methods (`extend SlugSearch`). `findBySlug` keeps its Ruby name
   `find_by_slug` through `@:native`.
3. `LegacyPost`: an extern for a Ruby-owned class that already includes and
   extends those modules. No Ruby file is generated for it.
4. `PureHaxeDecoratedInstance` and `PureHaxeDecoratedClassMethods`: contracts
   for a Ruby module that a Haxe-owned class will use.
5. `HaxeOwnedPost`: a Haxe-owned class that emits `include Decorated` and
   `extend Decorated`. The injected members are type stubs and have no method
   body in the generated class.
6. `HaxeAuthoredDecorated`: a Ruby module written in Haxe with `@:rubyModule`,
   then included.
7. `HaxeAuthoredClassMethods`: a Ruby module written in Haxe, then extended.
   `HaxeModulePost` uses both.
8. `RawDecoratedInstance`: a mixin contract used by the raw-backed class below.
9. `HaxeRawBackedPost`: one `__ruby__` call behind a typed method, allowed by
   `@:rubyAllowRaw` on that class only.
10. `StringMonkeyPatch` (in `StringMonkeyPatch.hx`): a `@:rubyPatch(String)`
    contract. With `using StringMonkeyPatch`, `"text".headline()` type-checks
    and emits a direct call on the String.
11. `HaxeOnlyLibrary`: a class with no Ruby support file and no raw Ruby.

## Limits

- The Ruby side is plain Ruby in
  [`support/extensions.rb`](support/extensions.rb). The generated program
  loads it with `require_relative`, so copy `support/` next to the output
  before you run the program by hand. The smoke test does this.
- A Haxe-owned class such as `HaxeOwnedPost` is a normal Ruby class, but it
  also carries the `__hx_name`/`__hx_fields` reflection shell. `__hx_fields`
  lists the erased stubs by name.
- There is no `@:rubyPrepend` scenario and no `@:rubyConcern` scenario here.
  `npm run test:ruby-extensions` compiles both in separate fixtures, and runs the
  `prepend` one.

## Run It

```bash
npm run test:ruby-extensions
```

The reviewed output is in `test/snapshots/m1/ruby_extensions`.

For more patterns, including metaprogramming-heavy libraries and
generator-assisted contracts, see
[`docs/ruby-extension-interop.md`](../../docs/ruby-extension-interop.md).
