package views;

import rails.action_view.HtmlNode;

typedef DroppedForStatementLocals = {
	var names:Array<String>;
}

// Negative fixture: this file must NOT compile.
//
// An `HtmlNode.For` render function is one `return` of markup, like the
// method body. `shout` would not exist inside the generated `each` block.

@:railsTemplate("invalid/_dropped_for_statement")
@:railsTemplateAst("render")
class DroppedForStatementView {
	public static function render(locals:DroppedForStatementLocals):HtmlNode {
		return HtmlNode.For(locals.names, name -> {
			var shout = name.toUpperCase();
			return HtmlNode.ExprText(shout);
		});
	}
}
