package negative;

import rails.action_view.H;
import rails.action_view.HtmlNode;
import rails.action_view.Template;
import views.HaxeShellView.LegacyBadgeLocals;

// Negative fixture: this file must not compile.
//
// Mistake: a render of the external ERB partial `legacy/badge` without the
// `tone` local, through the lower-level `H.partial` call and the unchecked
// `Template.external` path (no file check, but the locals are still typed).
// In plain Rails: `ActionView::Template::Error (undefined local variable or
// method 'tone')` when the page renders. Here `Template<LegacyBadgeLocals>`
// requires every local.
// Checked by `npm run test:rails-interop`, which compiles this file and
// requires the error below at this file.
// Expected compile error: Object requires field tone
class ExternalPartialMissingLocal {
	static function main() {
		var view:Class<ExternalPartialMissingLocalView> = null;
		Sys.println(view == null);
	}
}

@:railsTemplate("negative/external_partial_missing_local")
@:railsTemplateAst("render")
class ExternalPartialMissingLocalView {
	public static function render():HtmlNode {
		return H.partial((Template.external("legacy/badge") : Template<LegacyBadgeLocals>), {label: "missing tone"});
	}
}
