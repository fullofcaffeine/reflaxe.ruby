// Checks a public static method (fmt) that calls a private static method with the same name
// plus leading underscores (__fmt). The two must stay different methods; if they get the same
// Ruby name, fmt calls itself without end. From the 2026-11-29 compiler review.
class U {
	static function __fmt(s:String):String
		return "<" + s + ">";

	public static function fmt(s:String):String
		return __fmt(s);
}

class Main {
	static function main() {
		Sys.println(U.fmt("a"));
	}
}
