// Checks String.split with a space or a comma when parts are empty: repeated, leading, and
// trailing delimiters, and a tab that is not a space. From the 2026-11-29 compiler review.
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
		t("sp", () -> {
			p(s("a b  c").split(" "));
			p(s(" a").split(" "));
			p(s("a\tb").split(" "));
			p(s("a b").split(s(" ")));
			p(s("a  ").split(" "));
			p(s("a,,").split(","));
			p(s("a\n\nb").split("\n"));
		});
	}
}
