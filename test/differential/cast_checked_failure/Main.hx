// Checks that a checked cast to a wrong type (`cast(value, Type)`) throws. From the 2026-11-29 compiler review.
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
		t("cast", () -> {
			try {
				var s = cast(new Base(), Sub);
				p("no throw");
			} catch (e:Dynamic) {
				p("cast failed");
			}
			try {
				var i = cast("str", Int);
				p("no throw");
			} catch (e:Dynamic) {
				p("cast failed");
			}
		});
	}
}
