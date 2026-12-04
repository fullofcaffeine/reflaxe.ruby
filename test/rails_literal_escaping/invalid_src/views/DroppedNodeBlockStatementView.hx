package views;

import rails.action_view.HtmlNode;

typedef DroppedNodeBlockStatementLocals = {
	var name:String;
}

// Negative fixture: this file must NOT compile.
//
// A block used as a child node has the same limit as the method body: the
// ERB holds only its last expression. `greeting` would not exist at render
// time, so `<%= greeting %>` would raise NameError.

@:railsTemplate("invalid/_dropped_node_block_statement")
@:railsTemplateAst("render")
class DroppedNodeBlockStatementView {
	public static function render(locals:DroppedNodeBlockStatementLocals):HtmlNode {
		return HtmlNode.Fragment([
			{
				var greeting = "hi " + locals.name;
				HtmlNode.ExprText(greeting);
			}
		]);
	}
}
