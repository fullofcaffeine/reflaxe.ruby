/** Its enum is nested in Ruby, so this class body loads the file of the enum. **/
class Plugin extends Main.Loader {
	static var all = [Fast, Slow];

	public static function modes():String {
		return all.join(",");
	}

	public static function requireAgain():Int {
		return Main.Loader.requireRelative("asked");
	}
}

private enum Mode {
	Fast;
	Slow;
}
