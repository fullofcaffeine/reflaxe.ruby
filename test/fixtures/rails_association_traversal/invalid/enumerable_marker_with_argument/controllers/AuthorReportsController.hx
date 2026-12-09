package controllers;

// Invalid: `@:rubyEnumerable` is a marker and takes no arguments. The loop in
// `index` is where the compiler reads the marker.

@:rubyEnumerable("each_row")
@:native("LegacyRows")
extern class LegacyRows {
	public function new();
	public function iterator():Iterator<String>;
}

@:railsController
class AuthorReportsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function index():Void {
		var count = 0;
		for (row in new LegacyRows()) {
			count += row.length;
		}
		render({plain: Std.string(count)});
	}
}
