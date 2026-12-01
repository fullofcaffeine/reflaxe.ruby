// Cases from the numbers area that do not match the interpreter today:
// Int results that the interpreter wraps at 32 bits, `>>> 0` on a negative Int,
// the text of a Float (`1.0` prints as `1` on the interpreter, plus NaN, infinity, and exponent
// forms), the sign of `%` under ruby_first, and Float `%` by zero under ruby_first.
// See int_overflow_wrap, int_modulo_sign, and float_to_string for minimal programs. The Float
// digits and the names of NaN and the infinities are specific to the interpreter.
// Each case runs in a helper that catches an exception, so one failure does not hide the
// next case. From the 2026-11-29 compiler review.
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
		t("mul", () -> {
			var a = id(65536);
			var b = id(65536);
			p(a * b);
			p(id(100000) * id(100000));
			p(id(2147483647) + id(1));
			p(id(-2147483648) - id(1));
			p(-id(-2147483648));
		});
		t("mul2", () -> {
			var a = id(0x7fffffff);
			a++;
			p(a);
			a = id(0x7fffffff);
			a += 10;
			p(a);
			a = id(123456789);
			a *= 1000;
			p(a);
		});
		t("shift", () -> {
			p(id(1) << 31);
			p(id(1) << 32);
			p(id(1) << 33);
			p(id(-1) >>> 1);
			p(id(-1) >>> 0);
			p(id(-8) >> 1);
			p(id(-8) >>> 28);
			p(id(1) << id(-1));
			p(id(5) >> 33);
			p(id(0x40000000) << 1);
		});
		t("div", () -> {
			p(id(7) / id(2));
			p(id(-7) / id(2));
			p(Std.int(id(7) / id(2)));
			p(Std.int(id(-7) / id(2)));
			p(id(6) / id(3));
			p(id(1) / id(0));
			p(id(-1) / id(0));
			p(Math.isNaN(id(0) / id(0)));
		});
		t("mod", () -> {
			p(id(7) % id(3));
			p(id(-7) % id(3));
			p(id(7) % id(-3));
			p(id(-7) % id(-3));
			p(fid(-7.5) % fid(2));
			p(fid(7.5) % fid(-2));
			p(fid(5.5) % fid(2.5));
		});
		t("stdint", () -> {
			p(Std.int(3.7));
			p(Std.int(-3.7));
			p(Std.int(0.99));
			p(Std.int(-0.99));
			p(Std.int(1e10));
			p(Std.int(2147483648.0));
			p(Std.int(-2147483649.0));
			p(Std.int(fid(3000000000.0)));
		});
		t("round", () -> {
			p(Math.round(2.5));
			p(Math.round(-2.5));
			p(Math.round(0.5));
			p(Math.round(-0.5));
			p(Math.round(1.4999));
			p(Math.floor(-1.5));
			p(Math.ceil(-1.5));
			p(Math.floor(1.5));
			p(Math.ceil(1.2));
			p(Math.fround(1.5));
			p(Math.ffloor(-1.5));
			p(Math.fceil(1.2));
		});
		t("fstr", () -> {
			p(1.0);
			p(fid(1.0));
			p(1.5);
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
			p(2.5e-5);
			p(123456.789);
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
			p(Math.NaN == Math.NaN);
			p(Math.isNaN(Math.NaN));
			p(Math.isFinite(1e308 * 10));
			p(fid(1.0) / fid(0.0));
			p(Math.sqrt(-1));
			p(Math.max(1, Math.NaN));
			p(Math.min(-0.0, 0.0));
		});
		t("math", () -> {
			p(Math.abs(-3));
			p(Math.abs(-3.5));
			p(Math.pow(2, 10));
			p(Math.pow(2, 0.5));
			p(Math.sqrt(16));
			p(Math.max(1, 2));
			p(Math.min(1.5, 2));
			p(Math.floor(Math.PI * 1000));
			p(Math.exp(0));
			p(Math.log(1));
			p(Math.sin(0));
			p(Math.cos(0));
			p(Math.atan2(0, 1));
			p(Math.pow(0, 0));
			p(Math.pow(-8, 1 / 3));
		});
		t("parse", () -> {
			p(Std.parseInt("42"));
			p(Std.parseInt("  42abc"));
			p(Std.parseInt("abc"));
			p(Std.parseInt("0x1F"));
			p(Std.parseInt("-12"));
			p(Std.parseInt("12.9"));
			p(Std.parseInt(""));
			p(Std.parseInt("+5"));
			p(Std.parseInt("010"));
			p(Std.parseFloat("3.14"));
			p(Std.parseFloat("1e3"));
			p(Std.parseFloat("abc"));
			p(Std.parseFloat("2.5xyz"));
			p(Std.parseFloat(""));
			p(Std.parseFloat(".5"));
			p(Std.parseFloat("-1."));
			p(Std.parseInt(null));
		});
		t("cmp", () -> {
			p(id(1) == fid(1.0));
			p(id(3) < fid(3.5));
			p(id(1) + fid(0.5));
			p(id(3) * fid(1.0));
			var x:Float = id(3);
			p(x);
			p(x / 2);
			var i:Int = 7;
			var f:Float = i;
			p(f / 2);
			p(i / 2 * 2);
		});
		t("intfloat", () -> {
			var f:Float = 5;
			p(f);
			var g:Float = id(10) / id(5);
			p(g);
			p(Std.int(g));
			p(id(10) * 0.5);
			p(1e3);
			p(Std.string(fid(1000000.0)));
			p(fid(1e15));
			p(fid(1e16));
			p(fid(123456789.0) * 1000);
		});
		t("incovf", () -> {
			var a = [id(2147483647)];
			a[0]++;
			p(a[0]);
			var o = {v: id(2147483647)};
			o.v += 1;
			p(o.v);
			var u = -id(-2147483648);
			p(u);
			p(id(46341) * id(46341));
			p(Std.int(Math.abs(id(-2147483648))));
		});
		t("fmod0", () -> {
			p(Math.isNaN(fid(5.0) % fid(0.0)));
			p(Std.int(fid(5.9)) % 2);
		});
		t("const", () -> {
			p(65536 * 65536);
			p(1 << 31);
			p(2147483647 + 1);
			p(-7 % 3);
			p(7 >>> 1);
			p(-7 >> 1);
			p(1.0 * 3);
			p(10 / 4);
			p(0x7FFFFFFF * 2);
		});
	}
}
