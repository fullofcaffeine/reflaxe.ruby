// Cases from the numbers area that do not match the interpreter today. All of them are about
// the text of a Float: a whole-number Float prints as 1.0 (the interpreter prints 1), the
// digits of some values, and the names of NaN and the infinities. Some of this text is
// specific to the interpreter (see the oracle caveats in test/differential/README.md).
// Int width and the sign of `%` are intentional profile differences, checked by
// int_overflow_wrap and int_modulo_sign. The cases of this area that match are in area_num.
// Each case runs in a helper that catches an exception, so one failure does not hide the
// next case. From the 2026-11-29 compiler review; divided on 2026-12-01.
class Main {
	static function t(name:String, f:Void->Void) {
		try {
			f();
		} catch (e:Dynamic) {
			Sys.println(name + " EXC");
		}
	}

	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function id(i:Int):Int
		return i;

	static function fid(f:Float):Float
		return f;

	static function main() {
		t("div", () -> {
			p(id(6) / id(3));
			p(id(1) / id(0));
			p(id(-1) / id(0));
		});
		t("round", () -> {
			p(Math.fround(1.5));
			p(Math.ffloor(-1.5));
			p(Math.fceil(1.2));
		});
		t("fstr", () -> {
			p(1.0);
			p(fid(1.0));
			p(1e21);
			p(1e20);
			p(1.0e-7);
			p(123456789012345680.0);
			p(0.1 + 0.2);
			p(fid(100.0));
			p(-0.0);
			p(fid(0.0) * -1);
			p(1 / 3);
			p(1e100);
			p(5e-324);
			p(1.7976931348623157e308);
			p(fid(3.0) * 2);
		});
		t("fstr2", () -> {
			Sys.println(1.0);
			Sys.println("" + fid(2.0));
			Sys.println('${fid(4.0)}');
			trace(fid(1.0));
			Sys.println(Std.string(fid(1e21)));
			Sys.println(fid(7.0) + "x");
			var d:Dynamic = fid(8.0);
			Sys.println(d);
			Sys.println([fid(1.0), 2.5]);
			Sys.println({a: fid(1.0)}.a);
		});
		t("special", () -> {
			p(Math.NaN);
			p(Math.POSITIVE_INFINITY);
			p(Math.NEGATIVE_INFINITY);
			p(fid(1.0) / fid(0.0));
			p(Math.sqrt(-1));
			p(Math.max(1, Math.NaN));
			p(Math.min(-0.0, 0.0));
		});
		t("math", () -> {
			p(Math.pow(2, 10));
			p(Math.pow(2, 0.5));
			p(Math.sqrt(16));
			p(Math.exp(0));
			p(Math.log(1));
			p(Math.sin(0));
			p(Math.cos(0));
			p(Math.atan2(0, 1));
			p(Math.pow(0, 0));
			p(Math.pow(-8, 1 / 3));
		});
		t("parse", () -> {
			p(Std.parseFloat("1e3"));
			p(Std.parseFloat("abc"));
			p(Std.parseFloat(""));
			p(Std.parseFloat("-1."));
		});
		t("cmp", () -> {
			p(id(3) * fid(1.0));
			var i:Int = 7;
			p(i / 2 * 2);
		});
		t("intfloat", () -> {
			var g:Float = id(10) / id(5);
			p(g);
			p(id(10) * 0.5);
			p(1e3);
			p(Std.string(fid(1000000.0)));
			p(fid(1e15));
			p(fid(1e16));
			p(fid(123456789.0) * 1000);
		});
		t("const", () -> {
			p(1.0 * 3);
		});
		// From area_misc_gaps: a whole-number Float from a division and in JSON text.
		t("expr", () -> {
			var a = 7;
			var b = 2;
			p((a / b) * 2);
			p(1 + 2 * 3 - 4 / 2);
			p(8 / 4 / 2);
			p(haxe.Json.stringify([1.0, 2.5]));
		});
	}
}
