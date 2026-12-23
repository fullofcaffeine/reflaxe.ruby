class Bare {
	public static var u:Int;

	static function __init__() {
		Sys.println("Bare.init u=" + u + " helper " + help());
		u = 5;
	}

	static function help()
		return "h" + Yak.m;

	public static function get()
		return u;
}
