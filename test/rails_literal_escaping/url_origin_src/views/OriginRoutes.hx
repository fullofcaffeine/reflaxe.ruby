package views;

import rails.routing.RouteParam;

/** Route helpers in the form that `hxruby:gen:routes` writes. **/
@:native("self")
extern class OriginRoutes {
	@:native("root_path")
	@:railsRoutePath("/")
	public static function rootPath():String;

	@:native("home_path")
	@:railsRoutePath("/(:locale)")
	public static function homePath():String;

	@:native("home_url")
	@:railsRoutePath("/(:locale)")
	public static function homeUrl():String;

	@:native("todos_path")
	@:railsRoutePath("/todos")
	public static function todosPath():String;

	@:native("todo_path")
	@:railsRoutePath("/todos/:id")
	public static function todoPath(id:RouteParam):String;

	// As in a Routes.hx of an earlier release: no recorded path.
	@:native("notes_path")
	public static function notesPath():String;
}

/** The root route as earlier releases wrote it. **/
@:native("self")
extern class OldOriginRoutes {
	@:native("root_path")
	public static function rootPath():String;
}
