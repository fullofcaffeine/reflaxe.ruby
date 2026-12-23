package app.app;

/** `App::App::App`: both inner names hide the package module `App`. **/
class App {
	static var all:Array<App> = [new App()];

	public function new() {}

	public static function count(n:Int):Int {
		return n + all.length;
	}

	public static function fail():String {
		try {
			throw new app.Oops("lost");
		} catch (e:app.Oops) {
			return e.message + app.Top.name;
		}
	}
}
