import rails.action_view.H;
import rails.action_view.HtmlNode;
import routes.Routes;

@:railsTemplate("todos/bad_route_param")
@:railsTemplateAst("render")
class BadTypedRouteParamView {
	public static function render():HtmlNode {
		return H.linkTo("Broken", Routes.rootPath({id: 1}), []);
	}
}

class Main {
	static function main() {}
}
