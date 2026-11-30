// Checks `throw` used where a value is expected (a ternary branch, the value of a try). From the 2026-11-29 compiler review.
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
		t("throw-val", () -> {
			var v = try {
				Std.parseInt("x") == null ?throw "bad":1;
			} catch (e:String)
				-1;
			p(v);
			var w:Int = (v < 0) ? 5 : throw "no";
			p(w);
		});
	}
}
