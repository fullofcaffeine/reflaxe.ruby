package views;

import models.ScopeAuthor;
import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// A field ref as the link text would emit
// `link_to ScopeAuthor.f.email, "/scope_authors"`.
@:railsTemplate("scope/_ref_label_link_to")
@:railsTemplateAst("render")
class RefLabelLinkToView {
	public static function render():HtmlNode {
		return <link_to text=${ScopeAuthor.f.email} url="/scope_authors" />;
	}
}
