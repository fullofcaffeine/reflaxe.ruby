package views;

import rails.action_view.HtmlNode;

typedef UnknownModelFormLocals = {
	var draft:{title:String};
}

// Negative fixture: this file must NOT compile.
//
// The record is a plain object, not a `@:railsModel`, so there is no param key
// to derive. The compiler asks for a scope and does not guess one.

@:railsTemplate("scope/_unknown_model_form")
@:railsTemplateAst("render")
class UnknownModelFormView {
	public static function render(locals:UnknownModelFormLocals):HtmlNode {
		return <form_with model=${locals.draft} url="/scope_notes">
			<text_field name="title" />
		</form_with>;
	}
}
