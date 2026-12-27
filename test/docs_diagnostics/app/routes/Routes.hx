package routes;

import rails.routing.RouteParam;

// The shape that `rake hxruby:gen:routes` writes.
@:native("self")
extern class Routes {
	@:native("root_path")
	@:railsRoutePath("/")
	public static function rootPath():String;

	@:native("todos_path")
	@:railsRoutePath("/todos")
	public static function todosPath():String;

	@:native("todo_path")
	@:railsRoutePath("/todos/:id")
	public static function todoPath(id:RouteParam):String;

	@:native("page_path")
	@:railsRoutePath("/*page")
	public static function pagePath(page:RouteParam):String;
}
