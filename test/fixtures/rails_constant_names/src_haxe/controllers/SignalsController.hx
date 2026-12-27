package controllers;

@:railsController
class SignalsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function index():Void {
		render({plain: new Signal(4).show()});
	}
}
