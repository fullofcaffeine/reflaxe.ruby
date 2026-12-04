package views;

import rails.action_view.HtmlNode;

typedef DroppedHelperStatementLocals = {
	var name:String;
}

// Negative fixture: this file must NOT compile.
//
// A view-local helper is inlined as its returned expression. The `trace`
// call before the `return` would never run in the generated ERB.

@:railsTemplate("invalid/_dropped_helper_statement")
@:railsTemplateAst("render")
class DroppedHelperStatementView {
	static function greeting(name:String):String {
		trace(name);
		return "hi " + name;
	}

	public static function render(locals:DroppedHelperStatementLocals):HtmlNode {
		return <p>${greeting(locals.name)}</p>;
	}
}
