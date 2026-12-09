package views;

import models.ScopeAuthor;
import models.ScopeNote;
import rails.action_view.HtmlNode;

typedef CrossModelBoundFieldLocals = {
	var note:ScopeNote;
}

// Negative fixture: this file must NOT compile.
//
// A record-bound form keeps the form-scope rule: `ScopeAuthor.f.email` would
// emit `form.text_field :email`, and `ScopeNote` has no `email` attribute.

@:railsTemplate("scope/_cross_model_bound_field")
@:railsTemplateAst("render")
class CrossModelBoundFieldView {
	public static function render(locals:CrossModelBoundFieldLocals):HtmlNode {
		return <form_with model=${locals.note} url="/scope_notes" scope=${ScopeNote.railsParamKey} local>
			<text_field name=${ScopeAuthor.f.email} />
		</form_with>;
	}
}
