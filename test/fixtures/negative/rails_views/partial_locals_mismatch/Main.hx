import models.Todo;
import rails.action_view.H;
import rails.action_view.HtmlNode;
import rails.action_view.Template;
import views.TodoSummaryView;

@:railsTemplate("todos/bad_partial")
@:railsTemplateAst("render")
class BadTypedPartialView {
	public static function render(todos:Array<Todo>):HtmlNode {
		return H.partial(Template.of(TodoSummaryView), {items: todos});
	}
}

class Main {
	static function main() {}
}
