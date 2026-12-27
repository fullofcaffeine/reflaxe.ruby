import models.Todo;
import rails.macros.ParamsMacro;

@:railsController
class BadUnknownParamsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function create() {
		ParamsMacro.requirePermit(this.params(), Todo.railsParamKey, [Todo.f.missing]);
	}
}

class Main {
	static function main() {}
}
