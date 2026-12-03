// Cases from the null handling area that did not match the interpreter before 2026-12-03:
// the text of a whole-number Float after Null<Float> arithmetic, and two Std.isOfType results
// between Int and Float.
// Each case runs in a helper that catches an exception, so one failure does not hide the
// next case. From the 2026-11-29 compiler review.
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

	static function main() {
		t("nullfloat-arith", () -> {
			var c:Null<Float> = 1.5;
			p(c * 2);
		});
		t("std", () -> {
			p(Std.isOfType(1, Float));
			p(Std.isOfType(1.0, Int));
		});
	}
}
