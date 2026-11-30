// Checks a static initializer that reads a static of a class that is declared later
// (`S1.b = S2.x + 1`). Haxe initializes S2 first. From the 2026-11-29 compiler review.
class S1 {
	public static var b:Int = S2.x + 1;
}

class S2 {
	public static var x:Int = 10;
}

class Main {
	static function main() {
		Sys.println(S1.b);
	}
}
