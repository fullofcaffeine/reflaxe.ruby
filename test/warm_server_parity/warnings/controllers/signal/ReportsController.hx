package controllers.signal;

// Ruby has a module `Signal`, so this class gets the name
// `Signal_::ReportsController`, and Rails looks for `Signal::ReportsController`.
@:railsController
class ReportsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function index():Void {}

	public function show():Void {}
}
