package controllers;

// No class refers to this controller. Without `AppSources` its mistake has no error.
@:railsController
class PagesController extends rails.action_controller.Base {
	public function index() {
		rendr({plain: "home"});
	}
}
