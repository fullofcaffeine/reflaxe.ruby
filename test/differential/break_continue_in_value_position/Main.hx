// Checks `break` and `continue` used where a value is expected (a ternary branch, an if
// branch of a variable initializer) inside a for loop. From the 2026-11-29 compiler review.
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
		t("break-val", () -> {
			var out = [];
			for (i in 0...5) {
				var x = i == 3?break:i;
				out.push(x);
			}
			p(out);
			out = [];
			for (i in 0...5) {
				var x = if (i % 2 == 0) continue
				else
					i;
				out.push(x);
			}
			p(out);
		});
	}
}
