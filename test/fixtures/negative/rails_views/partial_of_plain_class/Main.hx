import rails.action_view.HtmlNode;

// The error names the class in the tag, and no line points into the compiler.

@:railsTemplate("todos/bad_partial")
class BadPartialView {
	public static function render(title:String):HtmlNode {
		return <div>
			<partial template=${PlainView} locals=${{title: title}} />
		</div>;
	}
}

class PlainView {}

class Main {
	static function main() {}
}
