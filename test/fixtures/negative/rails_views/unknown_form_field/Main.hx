import models.Todo;
import rails.action_view.HtmlNode;

@:railsTemplate("todos/bad_typed_field")
@:railsTemplateAst("render")
class BadTypedFieldView {
	public static function render():HtmlNode {
		return <form_with url="/todos" scope=${Todo.railsParamKey}><text_field name=${Todo.f.missing} /></form_with>;
	}
}

class Main {
	static function main() {}
}
