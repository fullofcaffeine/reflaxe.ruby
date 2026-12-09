package views;

import models.ScopeAuthor;
import models.ScopeNote;
import rails.action_view.HtmlNode;

typedef ModelScopeMismatchLocals = {
	var author:ScopeAuthor;
}

// Negative fixture: this file must NOT compile.
//
// The form is bound to a `ScopeAuthor` record but posts `scope_note[...]`.
// `HtmlNode.FormWithModel` ties the record type to the scope key, so Haxe
// reports a type error.

@:railsTemplate("scope/_model_scope_mismatch")
@:railsTemplateAst("render")
class ModelScopeMismatchView {
	public static function render(locals:ModelScopeMismatchLocals):HtmlNode {
		return <form_with model=${locals.author} url="/scope_notes" scope=${ScopeNote.railsParamKey} local>
			<text_field name=${ScopeNote.f.title} />
		</form_with>;
	}
}
