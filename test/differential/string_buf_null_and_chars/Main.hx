// Checks StringBuf: add with null, Int, Float, and Bool, addChar, addSub, and length. From the 2026-11-29 compiler review.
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

	static function s(x:String):String
		return x;

	static function main() {
		t("n4", () -> {
			var n:String = null;
			var sb = new StringBuf();
			sb.add(n);
			sb.add(1);
			sb.add(1.5);
			sb.add(true);
			p(sb.toString());
		});
		t("n5", () -> {
			var sb = new StringBuf();
			sb.addChar(65);
			sb.addSub("hello", 1, 2);
			p(sb.toString());
			p(sb.length);
		});
	}
}
