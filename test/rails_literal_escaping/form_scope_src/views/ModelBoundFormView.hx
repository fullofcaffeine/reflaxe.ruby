package views;

import models.ScopeNote;
import rails.action_view.HtmlNode;

typedef ModelBoundFormLocals = {
	var note:ScopeNote;
}

// Positive fixture: this file must compile to the exact ERB that the smoke
// test lists.
//
// `model=${locals.note}` binds the form to a record, as in Rails
// `form_with model: note`. The record and the typed scope name the same model
// (`ScopeNote`), so the form compiles, and `<field_errors>` reads the errors
// of that record through `form.object`.

@:railsTemplate("scope/_model_bound_form")
@:railsTemplateAst("render")
class ModelBoundFormView {
	public static function render(locals:ModelBoundFormLocals):HtmlNode {
		return <form_with model=${locals.note} url="/scope_notes" scope=${ScopeNote.railsParamKey} local>
			<text_field name=${ScopeNote.f.title} />
			<field_errors name=${ScopeNote.f.title} class="error" />
		</form_with>;
	}
}
