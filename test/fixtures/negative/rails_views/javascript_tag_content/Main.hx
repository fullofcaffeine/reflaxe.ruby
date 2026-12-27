import rails.action_view.H;
import rails.action_view.HtmlNode;

@:railsTemplate("todos/invalid_javascript_tag")
@:railsTemplateAst("render")
class InvalidJavascriptTagView {
	public static function render():HtmlNode {
		return H.javascriptTag(42, []);
	}
}

/** The content of `javascript_tag` is a script sink: only a string literal or a TrustedScript is accepted. **/
class Main {
	static function main() {}
}
