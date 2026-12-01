// Checks `+` with a String and null, and with Dynamic operands: Haxe gives `"s" + null == "snull"`
// and chooses concatenation or addition at run time for Dynamic values. Also string interpolation
// and `+=` with a null String. From the 2026-11-29 compiler review.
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
		t("dyn-str-num", () -> {
			var a:Dynamic = "s";
			var b:Dynamic = 1;
			p(a + b);
		});
		t("dyn-num-str", () -> {
			var a:Dynamic = 1;
			var b:Dynamic = "s";
			p(a + b);
		});
		t("dyn-num-num", () -> {
			var a:Dynamic = 1;
			var b:Dynamic = 2;
			p(a + b);
		});
		t("dyn-str-null", () -> {
			var a:Dynamic = "s";
			var b:Dynamic = null;
			p(a + b);
		});
		t("str-dyn", () -> {
			var b:Dynamic = 1.5;
			p("s" + b);
			var n:Dynamic = null;
			p("s" + n);
		});
		t("str-nullstr", () -> {
			var n:String = null;
			p("s" + n);
		});
		t("str-fn-null", () -> {
			function f():String
				return null;
			p("s" + f() + "!");
			var m = new Map<String, String>();
			p("v=" + m["k"]);
			var a:Array<String> = [];
			p("e=" + a[0]);
		});
		t("interp-null", () -> {
			var n:String = null;
			p('x${n}y');
			var m = new Map<String, String>();
			p('v=${m["k"]}');
		});
		t("str-add-assign", () -> {
			var s = "a";
			var n:String = null;
			s += n;
			p(s);
		});
		t("T-generic", () -> {
			p(g("a", "b"));
			p(g2(null));
		});
	}

	static function g<T>(a:T, b:T):String
		return "" + a + b;

	static function g2(s:Null<String>):String
		return "[" + s + "]";
}
