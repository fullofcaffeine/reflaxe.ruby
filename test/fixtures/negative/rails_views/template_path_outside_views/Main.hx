import rails.action_view.HtmlNode;

@:railsTemplate("../bad")
@:railsTemplateAst("render")
class BadTemplatePathView {
	public static function render():HtmlNode {
		return <div>bad</div>;
	}
}

class Main {
	static function main() {}
}
