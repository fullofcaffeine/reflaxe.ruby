package routes;

// The Rails route helpers of this example, as typed Haxe functions.
//
// In a Rails app, `bundle exec rake hxruby:gen:routes` writes this file from the
// routes of the app. This example has no Rails app, so it keeps a written copy.
// `scripts/ci/action-controller-params-smoke.js` calls each helper in Rails.
@:native("self")
extern class Routes {
	@:native("todos_path")
	@:railsRoutePath("/todos")
	public static function todosPath():String;

	@:native("runtime_path")
	@:railsRoutePath("/runtime")
	public static function runtimePath():String;

	@:native("runtime_head_status_path")
	@:railsRoutePath("/runtime-head-status")
	public static function runtimeHeadStatusPath():String;

	@:native("runtime_head_named_status_path")
	@:railsRoutePath("/runtime-head-named-status")
	public static function runtimeHeadNamedStatusPath():String;
}
