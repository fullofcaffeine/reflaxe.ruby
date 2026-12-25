import rails.macros.ControllerDsl.*;

@:railsController
class NotesController extends rails.action_controller.Base {
	static final lifecycle = {
		aroundAction(noMetadata);
		aroundAction(blockWithValue);
		beforeAction(allowed);
	};

	public function index():Void {}

	function noMetadata(action:() -> Void):Void {
		action();
	}

	@:rubyBlockArg
	function blockWithValue(action:Int->Void):Void {
		action(1);
	}

	@:rubyBlockArg
	function allowed(action:() -> Void):Void {
		action();
	}
}

class Main {
	static function main() {
		trace(NotesController != null);
	}
}
