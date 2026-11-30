// Checks String methods on a string with a character outside the BMP (length, charAt,
// charCodeAt, substr, indexOf, split, fromCharCode). From the 2026-11-29 compiler review.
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
		t("u", () -> {
			var e = s("a😀b");
			p(e.length);
			p(e.charAt(1) == "😀");
			p(e.charAt(2));
			p(e.substr(1, 1) == "😀");
			p(e.substr(2));
			p(e.substring(2));
			p(e.indexOf("b"));
			p(e.lastIndexOf("b"));
			p(e.split("").length);
			p(e.charCodeAt(3));
			p(e.charCodeAt(2));
			p(StringTools.fastCodeAt(e, 2));
			p(String.fromCharCode(0x1F600) == "😀");
			p(e.toUpperCase().length);
			p(e.indexOf("b", 3));
			p(StringTools.lpad(e, " ", 6).length);
		});
	}
}
