package views;

import models.ScopeAuthor;
import models.ScopeNote;
import rails.action_view.H;
import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// The lower-level `H.formWith(...)` facade builds the same `HtmlNode` values,
// so it gets the same check as HHX markup.
@:railsTemplate("scope/_cross_model_facade")
@:railsTemplateAst("render")
class CrossModelFacadeView {
	public static function render():HtmlNode {
		return H.formWith("/scope_notes", ScopeNote.railsParamKey, [], [H.hiddenField(ScopeAuthor.f.email, "x")]);
	}
}
