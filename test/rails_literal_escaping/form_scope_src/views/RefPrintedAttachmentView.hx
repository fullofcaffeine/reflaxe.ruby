package views;

import models.ScopeAuthor;
import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// An attachment ref is a compile-time name too, also as an operand of a
// larger expression. It would emit `"Avatar: #{ScopeAuthor.attachments.avatar}"`.
@:railsTemplate("scope/_ref_printed_attachment")
@:railsTemplateAst("render")
class RefPrintedAttachmentView {
	public static function render():HtmlNode {
		return <p>${"Avatar: " + ScopeAuthor.attachments.avatar}</p>;
	}
}
