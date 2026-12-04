package views;

import models.ScopeAuthor;
import models.ScopeNote;
import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// The rule follows the form through nested markup, and `<field_errors>` and
// the `<name>Field` ref form are checked like the input tags.
@:railsTemplate("scope/_cross_model_nested_field")
@:railsTemplateAst("render")
class CrossModelNestedFieldView {
	public static function render():HtmlNode {
		return <form_with url="/scope_notes" scope=${ScopeNote.railsParamKey} local>
			<div class="row"><field_errors name=${ScopeAuthor.emailField} /></div>
		</form_with>;
	}
}
