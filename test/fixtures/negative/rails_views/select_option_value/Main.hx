import rails.action_view.HtmlNode;

@:railsTemplate("todos/invalid_form_select")
@:railsTemplateAst("render")
class InvalidFormSelectView {
	public static function render():HtmlNode {
		return <form_with url="/users" scope="user"><select name="role" options=${[{label: "Member", value: 42}]} /></form_with>;
	}
}

class Main {
	static function main() {}
}
