package routes;

/**
	The route helper of the Rails-owned page that `HaxeShellView` links to. In a
	Rails app, `bundle exec rake hxruby:gen:routes` writes this file from
	`config/routes.rb`. A helper that does not exist fails the Haxe compile.
**/
@:native("self")
extern class Routes {
	@:native("legacy_shell_path")
	@:railsRoutePath("/legacy-shell")
	public static function legacyShellPath():String;
}
