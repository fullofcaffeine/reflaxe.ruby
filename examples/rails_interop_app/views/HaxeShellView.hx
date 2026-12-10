package views;

import rails.action_view.HtmlNode;
import rails.action_view.Template;
import views.TypedWidgetView.TypedSummaryLocals;

/**
	The tones that `rails/app/views/legacy/_badge.html.erb` can show. The partial
	writes `tone` into the CSS class `legacy-badge--<tone>`, and
	`application.css` styles only `warm` and `cool`. In plain Rails a misspelled
	tone renders an unstyled badge and nothing reports it. As an enum abstract,
	a value outside this list fails the Haxe compile
	(`negative/BadgeToneTypo.hx`). Each value compiles to its plain String, so
	the generated ERB still passes `tone: "warm"`.
**/
enum abstract BadgeTone(String) to String {
	var Warm = "warm";
	var Cool = "cool";
}

typedef LegacyBadgeLocals = {
	var label:String;
	var tone:BadgeTone;
}

typedef HaxeShellLocals = {
	var title:String;
	var legacyBadgeLabel:String;
	var formattedPrice:String;
	var typedSummary:String;
}

// Gradual-adoption HHX shell.
//
// Demonstrates: a Haxe-owned template that composes existing ERB and generated
// HHX partials in the same Rails page.
// Type safety: `HaxeShellLocals` drives completion for `locals.*`; the
// `Template.existing("legacy/badge") : Template<LegacyBadgeLocals>` type
// ascription checks the locals object passed to an external Rails partial, and
// `Template.existing` checks that the ERB file exists. `Template.of` checks
// that the HHX view class exists.
// Limit: `LegacyBadgeLocals` is written by hand. Nothing compares it with the
// variables that `legacy/_badge.html.erb` reads.
// Try it: change `tone: Warm` to `tine: Warm` -> Object requires field tone
// Try it: change `tone: Warm` to `tone: Wram`
// -> Identifier 'Wram' is not part of views.BadgeTone
// Try it: change `"legacy/badge"` to `"legacy/badges"` in the `<partial>` tag
// -> Template.existing could not find a Rails ERB template for `legacy/badges`
//    under app/views or rails/app/views.
// IntelliSense: editors should complete `locals.title`, `locals.formattedPrice`,
// `Template.existing`, `Template.of`, and the required locals fields for each
// partial call.
// Ruby/Rails output: a normal Rails `.html.erb` template with `render partial:`
// calls; the external ERB file remains Rails-owned.
@:railsTemplate("mixed/haxe_shell")
@:railsTemplateAst("render")
class HaxeShellView {
	public static function render(locals:HaxeShellLocals):HtmlNode {
		return <main class="interop-page haxe-shell">
			<content_for name="head">
				<meta name="railshx-template" content="haxe-shell-with-legacy-rails" />
			</content_for>
			<section class="interop-hero">
				<span class="eyebrow">RailsHx gradual adoption</span>
				<h1>${locals.title}</h1>
				<p class="lede">Start with a quick Rails PoC, wrap the useful Ruby and ERB with typed Haxe contracts, then convert pieces to HHX when the shape settles.</p>
				<div class="interop-grid">
					<article class="panel">
						<span class="eyebrow">Haxe calls existing Ruby</span>
						<h2>${locals.formattedPrice}</h2>
						<p>LegacyPriceFormatter is plain Ruby. Haxe sees a typed extern and emits a normal Ruby constant call.</p>
					</article>
					<article class="panel">
						<span class="eyebrow">Haxe renders existing ERB</span>
						<partial template=${(Template.existing("legacy/badge") : Template<LegacyBadgeLocals>)} locals=${{
							label: locals.legacyBadgeLabel,
							tone: Warm
						}} />
						<p>The ERB partial is external Rails source; RailsHx type-checks the locals object before emitting the render call.</p>
					</article>
				</div>
				<partial template=${(Template.of(TypedWidgetView) : Template<TypedSummaryLocals>)} locals=${{
					title: "HHX island rendered from Haxe",
					count: 3,
					note: locals.typedSummary
				}} />
				<a class="cta-link" href="/legacy-shell">Open the legacy ERB shell consuming Haxe</a>
			</section>
		</main>;
	}
}
