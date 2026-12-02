// Checks that two Haxe names that give the same snake_case Ruby name stay different: locals
// and parameters such as fooBar and foo_bar, and members that @:native separates. Two members
// without @:native are a compile error (scripts/ci/ruby-name-collision-diagnostics.js).
// From the 2026-11-29 compiler review.
class CC {
	public var fooBar = 1;
	@:native("foo_bar_snake") public var foo_bar = 2;

	public function new() {}

	public function getX()
		return 3;

	@:native("get_x_snake") public function get_x()
		return 4;
}

class Main {
	static function main() {
		var fooBar = 1;
		var foo_bar = 2;
		Sys.println(fooBar + foo_bar * 10);
		var fooBAR = 4;
		var fooBar2 = 5;
		var foo_bar2 = 6;
		Sys.println(fooBAR * 100 + fooBar2 + foo_bar2 * 10);
		var o = new CC();
		Sys.println(o.fooBar + o.foo_bar * 10);
		Sys.println(o.getX() + o.get_x() * 10);
		Sys.println(f(1, 2));
	}

	static function f(aB:Int, a_b:Int)
		return aB * 10 + a_b;
}
