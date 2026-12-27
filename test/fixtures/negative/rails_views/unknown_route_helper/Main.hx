import rails.action_view.H;
import rails.action_view.HtmlNode;
import routes.Routes;

@:railsTemplate("todos/bad_route")
@:railsTemplateAst("render")
class BadTypedRouteView {
	public static function render():HtmlNode {
		return H.linkTo("Broken", Routes.missingPath(), []);
	}
}

class Main {
	static function main() {}
}
