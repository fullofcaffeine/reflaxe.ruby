package negative;

import rails.action_view.HtmlNode;
import rails.action_view.Template;
import views.HaxeShellView.LegacyBadgeLocals;

// Negative fixture: this file must not compile.
//
// Mistake: a misspelled tone (`Wram`) for the existing ERB partial
// `legacy/badge`, written with the `<partial>` tag that `HaxeShellView` uses.
// In plain Rails: the partial renders `class="legacy-badge legacy-badge--wram"`,
// which no CSS rule styles. No error is raised and no test fails unless it
// checks the class. Here `BadgeTone` lists the tones that exist.
// Checked by `npm run test:rails-interop`, which compiles this file and
// requires the error below at this file.
// Expected compile error: Identifier 'Wram' is not part of views.BadgeTone
class BadgeToneTypo {
	static function main() {
		var view:Class<BadgeToneTypoView> = null;
		Sys.println(view == null);
	}
}

@:railsTemplate("negative/badge_tone_typo")
@:railsTemplateAst("render")
class BadgeToneTypoView {
	public static function render():HtmlNode {
		return <section>
			<partial template=${(Template.existing("legacy/badge") : Template<LegacyBadgeLocals>)} locals=${{
				label: "Typo in the tone",
				tone: Wram
			}} />
		</section>;
	}
}
