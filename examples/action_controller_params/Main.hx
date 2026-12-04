import controllers.TodosController;

// Rails example: one controller with filters, strong params and responses.
//
// Demonstrates: `controllers/TodosController.hx` emits a normal
// `ActionController::Base` subclass. The `lifecycle` block is checked against
// the controller's real methods and actions.
// Mistake prevented: a filter that names a method that does not exist, or an
// `only:`/`except:` list that names an action that does not exist.
// In plain Rails (general knowledge): `before_action :authenticate_usr` raises
// `NoMethodError` on the first request that runs the filter.
// Try it: in `TodosController`, change `beforeAction(authenticateUser, ...)` to
// `beforeAction(authenticateUsr, ...)`
// -> before_action references missing controller method "authenticateUsr".
// Negative fixtures: `scripts/ci/action-controller-params-smoke.js`
// (`invalidLifecycleMissing`, `invalidLifecycleAction`, `invalidRender`,
// `invalidRedirect` and others).
// Limit: this controller permits params with string field names. That is the
// lower-level API. App code should pass model field refs such as
// `Todo.f.title`; see `examples/todoapp_rails`.
// Rails output: `app/controllers/todos_controller.rb`.
class Main {
	static function main() {
		var controller:TodosController = null;
		Sys.println(controller == null);
	}
}
