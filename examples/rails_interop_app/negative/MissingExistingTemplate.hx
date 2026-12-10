package negative;

import rails.action_view.H;
import rails.action_view.HtmlNode;
import rails.action_view.Template;
import views.HaxeShellView.LegacyBadgeLocals;

// Negative fixture: this file must not compile.
//
// Mistake: a render of an ERB partial that does not exist
// (`legacy/does_not_exist`).
// In plain Rails: `ActionView::MissingTemplate` when the page renders.
// Here `Template.existing` looks for the file under `app/views` and
// `rails/app/views` at compile time.
// Checked by `npm run test:rails-interop`, which compiles this file and
// requires the error below at this file.
// Expected compile error: Template.existing could not find a Rails ERB template for `legacy/does_not_exist`
class MissingExistingTemplate {
	static function main() {
		var view:Class<MissingExistingTemplateView> = null;
		Sys.println(view == null);
	}
}

@:railsTemplate("negative/missing_existing_template")
@:railsTemplateAst("render")
class MissingExistingTemplateView {
	public static function render():HtmlNode {
		return H.partial((Template.existing("legacy/does_not_exist") : Template<LegacyBadgeLocals>), {label: "Missing", tone: Warm});
	}
}
