# RailsHx Mixed Ruby/ERB Interop App

This sample shows the gradual adoption path for an existing Rails app or a quick Rails PoC that later gets typed Haxe layers.

## What It Proves

- Haxe can render an existing ERB partial through `Template.existing("legacy/badge")` while type-checking the locals object and checking that the Rails-owned ERB file exists.
- A value that the ERB turns into a CSS class can be a closed Haxe type: `BadgeTone` (`Warm`, `Cool`) lists the badge tones that `application.css` styles, and the generated ERB still passes the plain String `"warm"`.
- A Haxe controller can query, create and update a hand-written Rails model through a typed contract: `models/Product.hx` is an `extern` `@:railsModel` class for `rails/app/models/product.rb`, and RailsHx emits no Ruby for it.
- Haxe can call existing Ruby through a typed extern such as `@:native("LegacyPriceFormatter")`.
- Existing ERB can render a RailsHx-generated HHX partial through normal Rails `render partial:`.
- Existing Ruby/ERB can call a generated Haxe service as a normal Ruby constant, for example `Services::TypedStats.summary(...)`. The file is `app/lib/railshx/generated/services/typed_stats.rb`.

## What The Compiler Catches

Each row is one edit to this example and the compile error it causes. Each
error text was copied from a real compile. In a plain Rails app, most of these
mistakes are found when the page renders. Two are not found at all: a
misspelled tone renders a badge that no CSS rule styles, and a price passed
as the String `"12.99"` makes the Ruby service return `"$0.13"`.
(`npm run test:plain-rails-claims` checks the price, a missing local, and a
missing file. The tone is general CSS knowledge, which no test checks.)

| Edit | Compile error |
|---|---|
| `views/HaxeShellView.hx`: rename the local `tone:` to `tine:` in the `legacy/badge` partial call. | `Object requires field tone`<!-- error: badge-local-name --> |
| `views/HaxeShellView.hx`: change `tone: Warm` to `tone: Wram`. | `Identifier 'Wram' is not part of views.BadgeTone`<!-- error: badge-tone-typo --> |
| `views/HaxeShellView.hx`: change `Template.existing("legacy/badge")` to `Template.existing("legacy/badges")`. | ``Template.existing could not find a Rails ERB template for `legacy/badges` under app/views or rails/app/views.``<!-- error: existing-partial-missing --> |
| `views/HaxeShellView.hx`: change `Routes.legacyShellPath()` to `Routes.legacyShelPath()`. | `Class<routes.Routes> has no field legacyShelPath`<!-- error: interop-route-typo --> |
| `controllers/MixedController.hx`: change `LegacyPriceFormatter.call(1299)` to `LegacyPriceFormatter.call("12.99")`. | `String should be Int ... For function argument 'cents'`<!-- error: ruby-service-type --> |
| `controllers/MixedController.hx`: delete the `typedSummary:` local from the render call. | `ViewMacro.renderTemplate locals do not match the Template<TLocals> contract. Missing: typedSummary.`<!-- error: summary-local-missing --> |
| `views/HaxeShellView.hx`: change `count: 3` to `count: "3"` in the `TypedWidgetView` partial call. | `String should be Int`<!-- error: widget-local-type --> |

To try one, make the edit and compile with the command in
[`examples/README.md`](../README.md#compile-one-example), with
`-D reflaxe_ruby_rails`.

## Negative Fixtures

Each file in [`negative/`](negative) makes one of these mistakes and names
its compile error in an `Expected compile error:` line.
`npm run test:rails-interop` compiles each file and fails unless the compile
fails with that error at that file.

| Fixture | Mistake | Compile error |
|---|---|---|
| [`BadgeToneTypo.hx`](negative/BadgeToneTypo.hx) | A misspelled tone in a `<partial>` tag. | `Identifier 'Wram' is not part of views.BadgeTone`<!-- error: fixture-badge-tone-typo --> |
| [`PriceAsString.hx`](negative/PriceAsString.hx) | `LegacyPriceFormatter.call("12.99")`, a String where the Ruby service takes Integer cents. | `String should be Int`<!-- error: fixture-price-as-string --> |
| [`ExternalPartialMissingLocal.hx`](negative/ExternalPartialMissingLocal.hx) | A missing local, through the lower-level `H.partial` call and `Template.external`. | `Object requires field tone`<!-- error: fixture-external-partial-missing-local --> |
| [`MissingExistingTemplate.hx`](negative/MissingExistingTemplate.hx) | A render of an ERB file that does not exist. | ``Template.existing could not find a Rails ERB template for `legacy/does_not_exist` ``<!-- error: fixture-missing-existing-template --> |

## What Stays Unchecked

- `LegacyBadgeLocals` is written by hand. Nothing compares it with the
  variables that `rails/app/views/legacy/_badge.html.erb` reads. If the ERB
  starts to read a new local, the Haxe type does not know.
- `BadgeTone` is also written by hand. Nothing compares it with the
  `legacy-badge--*` rules in `rails/app/assets/stylesheets/application.css`,
  and the Rails-owned `legacy/home.html.erb` still passes `tone: "cool"` as an
  unchecked String.
- The `LegacyPriceFormatter` extern is also written by hand. Nothing compares
  it with `rails/app/services/legacy_price_formatter.rb`.
- The columns, the associations and `displayPrice()` of `models/Product.hx` are
  written by hand here. In an app, `hxruby:adopt --schema --models Product`
  writes the columns from `db/schema.rb`. Nothing compares the methods with
  `rails/app/models/product.rb`.
- ERB and Ruby that call generated Haxe code are ordinary Ruby. A call such as
  `Services::TypedStats.summary(...)` in `legacy/home.html.erb` is not
  type-checked.
- The generated app is not free of compiler support code. It ships the runtime
  file `app/lib/railshx/runtime/hxruby/core.rb`, and a generated service such
  as `Services::TypedStats` carries `__hx_name` and `__hx_fields` methods.

## Workflow

Start with plain Rails for a PoC if that is fastest. When a boundary becomes valuable, wrap it instead of rewriting it immediately:

```haxe
enum abstract BadgeTone(String) to String {
	var Warm = "warm";
	var Cool = "cool";
}

typedef LegacyBadgeLocals = {
	var label:String;
	var tone:BadgeTone;
}

<partial template=${(Template.existing("legacy/badge") : Template<LegacyBadgeLocals>)} locals=${{
	label: locals.legacyBadgeLabel,
	tone: Warm
}} />
```

The external ERB stays Rails-owned source. RailsHx only owns the typed contract and the generated render call.

## Dev Loop

```bash
npm run test:rails-interop
```

The smoke lane compiles the Haxe sources and the negative fixtures, then materializes a disposable Rails app under `test/.generated/rails_interop`. The Rails-owned side of the app is committed under [`rails/`](rails): the legacy controller, service and ERB, the `Product` model and `db/schema.rb`, `config/routes.rb`, and the request tests in `test/controllers/`. The smoke copies that directory, adds only the generic host files (Gemfile, boot, application and database config), loads the schema into SQLite, and runs the request tests when Rails gems are available (`REQUIRE_RAILS=1` makes them mandatory).
