// Area fixture: Int and Float operations that agree with the interpreter (comparison, bit operations, shifts, hex, division, rounding, Math, parsing, and Float text). Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. From the 2026-11-29 compiler review.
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
		t("bit", () -> {
			p(~id(0));
			p(~id(5));
			p(id(-1) & 0xFF);
			p(id(0xF0) | id(0x0F));
			p(id(0xFF) ^ id(-1));
			p(id(0x80000000));
			p(0xFFFFFFFF);
			p(id(0xFFFFFFFF) + 1);
		});
		t("hex", () -> {
			p(StringTools.hex(255));
			p(StringTools.hex(255, 6));
			p(StringTools.hex(-1));
			p(StringTools.hex(-256, 4));
		});
		t("uint", () -> {
			var u:UInt = 0xFFFFFFFF;
			p(u);
			var u2:UInt = 3;
			var u3:UInt = 5;
			p(u2 - u3 > 0);
			p(u >> 1);
			p(u / 2);
			p(u % 10);
		});
		t("int64", () -> {
			var a = haxe.Int64.make(1, 0);
			p(haxe.Int64.toStr(a));
			var b = haxe.Int64.mul(haxe.Int64.ofInt(100000), haxe.Int64.ofInt(100000));
			p(haxe.Int64.toStr(b));
			p(Std.string(b.high) + ":" + Std.string(b.low));
		});
		t("random", () -> {
			var r = Std.random(10);
			p(r >= 0 && r < 10);
			var m = Math.random();
			p(m >= 0 && m < 1);
		});
		// The cases below moved here from area_num_gaps on 2026-12-01. They print Int
		// values or Floats with a fraction, so the Float text caveat does not apply.
		t("shift", () -> {
			p(id(1) << 31);
			p(id(1) << 32);
			p(id(1) << 33);
			p(id(-1) >>> 1);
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
			p(Math.isNaN(id(0) / id(0)));
		});
		t("stdint", () -> {
			p(Std.int(3.7));
			p(Std.int(-3.7));
			p(Std.int(0.99));
			p(Std.int(-0.99));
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
		});
		t("fraction", () -> {
			p(1.5);
			p(2.5e-5);
			p(123456.789);
			p(Math.abs(-3.5));
			p(Math.min(1.5, 2));
		});
		t("special", () -> {
			p(Math.NaN == Math.NaN);
			p(Math.isNaN(Math.NaN));
			p(Math.isFinite(1e308 * 10));
		});
		t("math", () -> {
			p(Math.abs(-3));
			p(Math.max(1, 2));
			p(Math.floor(Math.PI * 1000));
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
			p(Std.parseFloat("2.5xyz"));
			p(Std.parseFloat(".5"));
			p(Std.parseInt(null));
		});
		t("cmp", () -> {
			p(id(1) == fid(1.0));
			p(id(3) < fid(3.5));
			p(id(1) + fid(0.5));
			var x:Float = id(3);
			p(x);
			p(x / 2);
			var i:Int = 7;
			var f:Float = i;
			p(f / 2);
		});
		t("intfloat", () -> {
			var f:Float = 5;
			p(f);
			var g:Float = id(10) / id(5);
			p(Std.int(g));
		});
		t("const", () -> {
			p(1 << 31);
			p(7 >>> 1);
			p(-7 >> 1);
			p(10 / 4);
		});
	}
}
