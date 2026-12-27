package views;

import models.ScopeAuthor;
import models.ScopeNote;
import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// `<field_errors>` takes an association ref, because Rails puts the message of
// a missing record under the association. The rule of the form is the same.
@:railsTemplate("scope/_cross_model_association_errors")
@:railsTemplateAst("render")
class CrossModelAssociationErrorsView {
	public static function render():HtmlNode {
		return <form_with url="/scope_notes" scope=${ScopeNote.railsParamKey} local>
			<field_errors name=${ScopeAuthor.a.editor} />
		</form_with>;
	}
}
