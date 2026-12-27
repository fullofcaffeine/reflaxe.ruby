import rails.action_view.HtmlNode;

@:railsTemplate("controllers\\todos\\bad")
@:railsTemplateAst("render")
class BadTemplateBackslashPathView {
	public static function render():HtmlNode {
		return <div>bad</div>;
	}
}

class Main {
	static function main() {}
}
