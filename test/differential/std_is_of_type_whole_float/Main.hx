// Checks Std.isOfType with Int and Float for a Float that has a whole-number value. On the
// interpreter `Std.isOfType(1.0, Int)` is true. From the 2026-11-29 compiler review.
class Base {
	public function new() {}
}

class Sub extends Base {
	public var y = "y";
}

class Main {
	static function t(name:String, f:Void->Void) {
		try {
			f();
		} catch (e:Dynamic) {
			Sys.println(name + " EXC " + Std.string(e));
		}
	}

	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function ret(n:Int):Int {
		return n;
	}

	static function main() {
		t("isint", () -> {
			p(Std.isOfType(1.0, Int));
			p(Std.isOfType(2.0, Float));
			var d:Dynamic = 4.0;
			p(Std.isOfType(d, Int));
		});
	}
}
