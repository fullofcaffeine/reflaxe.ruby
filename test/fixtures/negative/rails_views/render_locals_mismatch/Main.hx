import models.Todo;
import rails.action_view.Template;
import rails.macros.ViewMacro;
import views.TodoIndexView;

@:railsController
class BadTodosController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function index() {
		var todos = Todo.incomplete();
		ViewMacro.renderTemplate(this, Template.of(TodoIndexView), {items: todos});
	}
}

class Main {
	static function main() {}
}
