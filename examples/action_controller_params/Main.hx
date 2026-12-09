import controllers.TodosController;
import test_haxe.controllers.StatusAssertionHaxeTest;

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
// The Haxe-authored request test `test_haxe/controllers/StatusAssertionHaxeTest.hx`
// asserts runtime `Status` values and emits
// `test/generated/controllers/status_assertion_haxe_test.rb`.
class Main {
	static function main() {
		var controller:TodosController = null;
		Sys.println(controller == null);
		// A `@:railsTest` class emits a test file and no Ruby constant, so a typed
		// null local is the compile-time reference that puts it in the build.
		var statusAssertionTest:Class<StatusAssertionHaxeTest> = null;
		Sys.println(statusAssertionTest == null);
	}
}
