package controllers;

// Fixture: how RailsHx reaches the private Haxe methods of a controller
// (haxe_ruby-fj0j.41).
//
// Rails runs every public instance method of a controller as an action, so
// the compiler emits the private methods `get_title` and `summary` below a
// Ruby `private` line, and `action_methods` lists only `index`.
// A call on the current object stays `self.summary()`, which Ruby allows for a
// private method. Haxe also allows a call on another receiver: in the static
// method `summaryOf`, through the public property `title` (its getter is
// private), and with `@:privateAccess` in `support.ReportLabels`. The compiler
// lowers those to `receiver.__send__(:name)`.
@:railsController
class ReportsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public var title(get, never):String;

	public function index():Void {
		render({plain: title + ": " + summary()});
	}

	public static function summaryOf(controller:ReportsController):String {
		return controller.summary();
	}

	function get_title():String {
		return "Reports";
	}

	function summary():String {
		return "ok";
	}
}
