package views;

import models.ScopeAuthor;
import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// An expression child is the label of `<button_to>`, the same as `text=`. A
// field ref there would emit `button_to ScopeAuthor.f.email, "/scope_authors"`.
@:railsTemplate("scope/_ref_label_button_to")
@:railsTemplateAst("render")
class RefLabelButtonToView {
	public static function render():HtmlNode {
		return <button_to url="/scope_authors">${ScopeAuthor.f.email}</button_to>;
	}
}
