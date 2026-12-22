package controllers;

import rails.macros.ControllerDsl.*;

// Fixture: the instance variables of a controller (haxe_ruby-fj0j.43).
//
// Rails runs every public instance method of a controller as an action, and
// the compiler declares each instance variable with `attr_accessor`. The
// private variable `heading`, which the filter `loadHeading` sets for the
// action, is declared below the Ruby `private` line, so `action_methods` lists
// only `index`. The static method `headingOf` reads the variable on a
// controller object that is not `self`: `controller.__send__(:heading)`.
@:railsController
class TallyController extends rails.action_controller.Base {
	static final lifecycle = {
		beforeAction(loadHeading);
	};

	var heading:String;

	public function index():Void {
		render({plain: heading});
	}

	public static function headingOf(controller:TallyController):String {
		return controller.heading;
	}

	function loadHeading():Void {
		heading = "Tally";
	}
}
