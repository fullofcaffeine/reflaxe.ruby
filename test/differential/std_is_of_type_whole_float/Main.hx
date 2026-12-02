// Checks Std.isOfType with Int and Float for a Float that has a whole-number value. The
// interpreter, JS, Python, PHP, and JVM all accept such a Float as an Int when it fits in 32
// bits, so docs/profiles.md gives Ruby the same rule. A typed catch uses the same check.
// From the 2026-11-29 compiler review; the contract was decided on 2026-12-01.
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

	static function float(f:Float):Float
		return f;

	static function main() {
		t("isint", () -> {
			p(Std.isOfType(1.0, Int));
			p(Std.isOfType(2.0, Float));
			var d:Dynamic = 4.0;
			p(Std.isOfType(d, Int));
			p(Std.isOfType(float(1.5), Int));
			p(Std.isOfType(float(3000000000.0), Int));
			p(Std.isOfType(float(-2147483648.0), Int));
			p(Std.isOfType(1, Float));
		});
		t("catch", () -> {
			try {
				throw float(1.0);
			} catch (e:Int) {
				Sys.println("caught as Int");
			} catch (e:Float) {
				Sys.println("caught as Float");
			}
		});
	}
}
