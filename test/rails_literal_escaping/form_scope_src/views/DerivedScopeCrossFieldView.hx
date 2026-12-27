package views;

import models.ScopeAuthor;
import models.ScopeNote;
import rails.action_view.HtmlNode;

typedef DerivedScopeCrossFieldLocals = {
	var note:ScopeNote;
}

// Negative fixture: this file must NOT compile.
//
// A derived scope is as strict as a written one: `ScopeAuthor.f.email` does not
// belong in a form that is bound to a `ScopeNote`.

@:railsTemplate("scope/_derived_scope_cross_field")
@:railsTemplateAst("render")
class DerivedScopeCrossFieldView {
	public static function render(locals:DerivedScopeCrossFieldLocals):HtmlNode {
		return <form_with model=${locals.note} url="/scope_notes">
			<text_field name=${ScopeAuthor.f.email} />
		</form_with>;
	}
}
