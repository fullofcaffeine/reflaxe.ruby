package views;

import models.ScopeAuthor;
import models.ScopeNote;
import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// An Active Storage attachment ref carries its model like a column ref.
@:railsTemplate("scope/_cross_model_attachment")
@:railsTemplateAst("render")
class CrossModelAttachmentView {
	public static function render():HtmlNode {
		return <form_with url="/scope_notes" scope=${ScopeNote.railsParamKey} local multipart>
			<file_field name=${ScopeAuthor.attachments.avatar} />
		</form_with>;
	}
}
