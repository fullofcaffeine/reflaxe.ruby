# RailsHx Mixed Ruby/ERB Interop App

This sample shows the gradual adoption path for an existing Rails app or a quick Rails PoC that later gets typed Haxe layers.

## What It Proves

- Haxe can render an existing ERB partial through `Template.existing("legacy/badge")` while type-checking the locals object and checking that the Rails-owned ERB file exists.
- Haxe can call existing Ruby through a typed extern such as `@:native("LegacyPriceFormatter")`.
- Existing ERB can render a RailsHx-generated HHX partial through normal Rails `render partial:`.
- Existing Ruby/ERB can call a generated Haxe service as a normal Ruby constant, for example `Services::TypedStats.summary(...)`. The file is `app/lib/railshx/generated/services/typed_stats.rb`.

## What The Compiler Catches

Each row is one edit to this example and the compile error it causes. Each
error text was copied from a real compile. In a plain Rails app, each of these
mistakes is found when the page renders. (That part is general Rails
knowledge. This repository does not test it.)

| Edit | Compile error |
|---|---|
| `views/HaxeShellView.hx`: rename the local `tone:` to `tine:` in the `legacy/badge` partial call. | `Object requires field tone` |
| `views/HaxeShellView.hx`: change `Template.existing("legacy/badge")` to `Template.existing("legacy/badges")`. | ``Template.existing could not find a Rails ERB template for `legacy/badges` under app/views or rails/app/views.`` |
| `controllers/MixedController.hx`: change `LegacyPriceFormatter.call(1299)` to `LegacyPriceFormatter.call("12.99")`. | `String should be Int ... For function argument 'cents'` |
| `controllers/MixedController.hx`: delete the `typedSummary:` local from the render call. | `ViewMacro.renderTemplate locals do not match the Template<TLocals> contract.` (The message does not name the missing field.) |
| `views/HaxeShellView.hx`: change `count: 3` to `count: "3"` in the `TypedWidgetView` partial call. | `String should be Int` |

To try one, make the edit and compile with the command in
[`examples/README.md`](../README.md#compile-one-example), with
`-D reflaxe_ruby_rails`.

The committed negative fixtures in `scripts/ci/rails-interop-smoke.js` cover a
missing local and a missing ERB file, through the lower-level `H.partial`
call. They do not yet cover the `<partial>` tag that this example uses, or
the extern argument type.

## What Stays Unchecked

- `LegacyBadgeLocals` is written by hand. Nothing compares it with the
  variables that `rails/app/views/legacy/_badge.html.erb` reads. If the ERB
  starts to read a new local, the Haxe type does not know.
- The `LegacyPriceFormatter` extern is also written by hand. Nothing compares
  it with `rails/app/services/legacy_price_formatter.rb`.
- ERB and Ruby that call generated Haxe code are ordinary Ruby. A call such as
  `Services::TypedStats.summary(...)` in `legacy/home.html.erb` is not
  type-checked.
- The generated app is not free of compiler support code. It ships the runtime
  file `app/lib/railshx/runtime/hxruby/core.rb`, and a generated service such
  as `Services::TypedStats` carries `__hx_name` and `__hx_fields` methods.

## Workflow

Start with plain Rails for a PoC if that is fastest. When a boundary becomes valuable, wrap it instead of rewriting it immediately:

```haxe
typedef LegacyBadgeLocals = {
	var label:String;
	var tone:String;
}

<partial template=${(Template.existing("legacy/badge") : Template<LegacyBadgeLocals>)} locals=${{
	label: locals.legacyBadgeLabel,
	tone: "warm"
}} />
```

The external ERB stays Rails-owned source. RailsHx only owns the typed contract and the generated render call.

## Dev Loop

```bash
npm run test:rails-interop
```

The smoke lane compiles the Haxe sources, materializes a disposable Rails app under `test/.generated/rails_interop`, copies the legacy Ruby/ERB files, and runs Rails request tests when Rails gems are available.
