import rails.action_view.HtmlNode;

@:railsTemplate("things/_other")
@:railsTemplateAst("render")
class OtherView {
	public static function render():HtmlNode {
		return <div/>;
	}

	public static function items():Array<String>
		return ["x"];
}

@:railsTemplate("things/_index")
@:railsTemplateAst("render")
class TestView {
	public static function render():HtmlNode {
		return <div>${OtherView.items().length}</div>;
	}
}

class Main {
	static function main() {
		var ref:Class<TestView> = null;
	}
}
