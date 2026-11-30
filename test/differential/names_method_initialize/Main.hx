// Checks a Haxe method named `initialize`. It must not replace the Ruby constructor, and a
// call to it must work. From the 2026-11-29 compiler review.
class M {
	public var v = 1;

	public function new() {
		v = 2;
	}

	public function initialize():String
		return "init" + v;
}

class Main {
	static function main() {
		var m = new M();
		Sys.println(m.v);
		Sys.println(m.initialize());
		Sys.println(m.v);
	}
}
