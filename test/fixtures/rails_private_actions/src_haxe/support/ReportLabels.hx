package support;

import controllers.ReportsController;

// A class that is not a Rails artifact reads a controller through the public
// property `title`, whose getter is private, and calls the private method
// `summary` with `@:privateAccess`. Both calls lower to `__send__`, because the
// controller declares the methods private in Ruby.
class ReportLabels {
	public static function heading(controller:ReportsController):String {
		return controller.title + " / " + @:privateAccess controller.summary();
	}
}
