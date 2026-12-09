package views;

import models.ScopeAuthor;
import models.ScopeNote;
import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// The form posts `scope_note[...]`. `ScopeAuthor.f.email` would emit
// `form.text_area :email`, a `scope_note[email]` parameter that `ScopeNote`
// does not have.
@:railsTemplate("scope/_cross_model_text_area")
@:railsTemplateAst("render")
class CrossModelTextAreaView {
	public static function render():HtmlNode {
		return <form_with url="/scope_notes" scope=${ScopeNote.railsParamKey} local>
			<text_area name=${ScopeAuthor.f.email} />
		</form_with>;
	}
}
