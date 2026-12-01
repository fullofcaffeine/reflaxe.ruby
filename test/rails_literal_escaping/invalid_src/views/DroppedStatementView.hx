package views;

import rails.action_view.HtmlNode;

typedef DroppedStatementLocals = {
	var name:String;
}

// Negative fixture: this file must NOT compile.
//
// The generated ERB contains only the returned markup. The `greeting` local
// would not exist at render time, so `<%= greeting %>` would raise NameError.
// The compiler must reject the statement instead of dropping it.

@:railsTemplate("invalid/_dropped_statement")
@:railsTemplateAst("render")
class DroppedStatementView {
	public static function render(locals:DroppedStatementLocals):HtmlNode {
		var greeting = "hi " + locals.name;
		return <p>${greeting}</p>;
	}
}
