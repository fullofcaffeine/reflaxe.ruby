// Area fixture: Int and Float operations that agree with the interpreter (comparison, bit operations, hex, parsing). Each case here matches the interpreter under both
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
	}
}
