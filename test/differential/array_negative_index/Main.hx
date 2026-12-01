// Checks a read at a negative array index. Haxe gives null; Ruby counts from the end. From the 2026-11-29 compiler review.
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
		t("neg-idx", () -> {
			var a = [1, 2, 3];
			var i = -1;
			p(a[i]);
			p(a[-2]);
			p(["x"][i]);
		});
	}
}
