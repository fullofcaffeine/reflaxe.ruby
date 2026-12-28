import rails.action_view.HtmlNode;

@:rubyNoEmit class Marker {
	public static var label:String = "erased";
}

@:railsTemplate("things/_index")
@:railsTemplateAst("render")
class TestView {
	public static function render():HtmlNode {
		return <div>${Marker.label}</div>;
	}
}

class Main {
	static function main() {
		var ref:Class<TestView> = null;
	}
}
