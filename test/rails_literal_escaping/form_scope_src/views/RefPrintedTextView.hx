package views;

import models.ScopeAuthor;
import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// Element text is not a label position, so the template printer reports
// the ref. It would emit `<%= ScopeAuthor.f.email %>`.
@:railsTemplate("scope/_ref_printed_text")
@:railsTemplateAst("render")
class RefPrintedTextView {
	public static function render():HtmlNode {
		return <p>${ScopeAuthor.f.email}</p>;
	}
}
