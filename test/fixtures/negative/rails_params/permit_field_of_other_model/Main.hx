import models.Todo;
import models.User;
import rails.macros.ParamsMacro;

@:railsController
class BadTypedParamsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function create() {
		ParamsMacro.requirePermit(this.params(), Todo.railsParamKey, [Todo.f.title, User.f.name]);
	}
}

class Main {
	static function main() {}
}
