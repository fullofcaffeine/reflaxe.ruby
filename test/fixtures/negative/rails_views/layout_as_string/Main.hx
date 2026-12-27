import models.Todo;
import rails.action_view.Template;
import rails.macros.ViewMacro;
import views.TodoIndexView;

@:railsController
class RawLayoutController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function index() {
		var todos = Todo.incomplete();
		ViewMacro.renderTemplateWithLayout(this, Template.of(TodoIndexView), {
			todos: todos,
			todoCount: todos.length,
			typedColumnCount: Todo.typedColumnCount(),
			sampleUser: models.User.first()
		}, "application");
	}
}

class Main {
	static function main() {}
}
