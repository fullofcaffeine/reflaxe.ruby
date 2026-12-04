package views;

import rails.action_view.HtmlNode;

typedef DroppedMarkupHelperStatementLocals = {
	var name:String;
}

// Negative fixture: this file must NOT compile.
//
// A view-local markup helper is lowered into the same ERB as its returned
// node. The `trace` call before the `return` would never run.

@:railsTemplate("invalid/_dropped_markup_helper_statement")
@:railsTemplateAst("render")
class DroppedMarkupHelperStatementView {
	static function badge(name:String):HtmlNode {
		trace(name);
		return <strong>${name}</strong>;
	}

	public static function render(locals:DroppedMarkupHelperStatementLocals):HtmlNode {
		return <p>${badge(locals.name)}</p>;
	}
}
