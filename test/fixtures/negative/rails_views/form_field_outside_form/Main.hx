import rails.action_view.HtmlNode;

@:railsTemplate("todos/bad_form")
@:railsTemplateAst("render")
class BadTypedFormView {
	public static function render():HtmlNode {
		return <text_field name="title" />;
	}
}

class Main {
	static function main() {}
}
