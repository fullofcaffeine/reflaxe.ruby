import models.Todo;
import rails.action_view.HtmlAttr;
import rails.action_view.HtmlNode;

@:railsTemplate("todos/bad_typed")
@:railsTemplateAst("render")
class BadTypedTemplateView {
	public static function render(todos:Array<Todo>):HtmlNode {
		return HtmlNode.Element("div", [HtmlAttr.Static("class", "bad")], [HtmlNode.ExprText(todos[0].missingTitle)]);
	}
}

class Main {
	static function main() {}
}
