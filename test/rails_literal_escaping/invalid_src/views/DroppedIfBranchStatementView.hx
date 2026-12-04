package views;

import rails.action_view.HtmlNode;

typedef DroppedIfBranchStatementLocals = {
	var name:String;
	var admin:Bool;
}

// Negative fixture: this file must NOT compile.
//
// An `HtmlNode.If` branch is one node. The statement before the node of the
// `else` branch would be dropped from the ERB, and `<%= label %>` would raise
// NameError.

@:railsTemplate("invalid/_dropped_if_branch_statement")
@:railsTemplateAst("render")
class DroppedIfBranchStatementView {
	public static function render(locals:DroppedIfBranchStatementLocals):HtmlNode {
		return HtmlNode.If(locals.admin, HtmlNode.Text("Admin"), {
			var label = "Guest " + locals.name;
			HtmlNode.ExprText(label);
		});
	}
}
