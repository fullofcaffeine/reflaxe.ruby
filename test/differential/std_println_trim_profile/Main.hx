// Sys.println of text that ends in a newline, and StringTools.trim/ltrim/rtrim next to NUL (bead haxe_ruby-d4ue.5). The portable profile matches the interpreter. ruby_first keeps Ruby
// puts and strip/lstrip/rstrip, which differ in these cases: an intentional difference, see docs/profiles.md "Text Output And Trimming".
// The proven Strings (bead haxe_ruby-xq5l.25: a literal, a local, a concatenation, Std.string) print without HXRuby.stringify and keep the
// same newline rule.
// Bead haxe_ruby-xq5l.26: portable keeps `puts` for a ternary whose branches cannot end in a newline, also nested and in parentheses, and
// writes the newline itself when a branch can end in one. `this` prints with its toString, which can end in a newline.
class Line {
	var text:String;

	public function new(text:String)
		this.text = text;

	public function show():Void
		Sys.println(this);

	public function toString():String
		return text;
}

class Main {
	static var flag = true;

	static function t(name:String, f:Void->Void) {
		try {
			f();
		} catch (e:Dynamic) {
			Sys.println(name + " EXC");
		}
	}

	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function s(x:String):String
		return x;

	static function codes(x:String):String
		return [for (i in 0...x.length) x.charCodeAt(i)].join(",");

	static function main() {
		t("println", () -> {
			Sys.println("nl\n");
			Sys.println(s("dyn\n"));
			Sys.println("");
			Sys.println(s("\n"));
			Sys.println("a\n\n");
			var f:Dynamic->Void = Sys.println;
			f("value\n");
			var d:Dynamic = "any\n";
			Sys.println(d);
			Sys.println([1, 2]);
			Sys.println(null);
			Sys.print("no newline");
			Sys.print("\n");
		});
		t("proven", () -> {
			var local = "local\n";
			Sys.println(local);
			Sys.println("multi\nline\n");
			Sys.println(local + "tail\n");
			Sys.println(Std.string("std\n"));
			Sys.println(StringTools.trim(" x ") + "\n");
			Sys.println(local.length > 0 ? "yes\n" : "no");
			Sys.println("ünï\n");
			Sys.println("last");
		});
		t("ternary", () -> {
			Sys.println(flag ? "a" : "b");
			Sys.println((!flag ? "c" : "d"));
			Sys.println(flag ? (flag ? "e" : "f") : "g");
			Sys.println(flag ? 1 : 2);
			Sys.println(flag ? "h\n" : "i");
			Sys.println(!flag ? "j" : "k\n");
			Sys.println(flag ? (flag ? "l\n" : "m") : "n");
			Sys.println(flag ? s("o\n") : "p");
			Sys.println("last");
		});
		t("this", () -> {
			new Line("plain").show();
			new Line("ends\n").show();
			Sys.println("last");
		});
		t("trim", () -> {
			p(codes(StringTools.trim(s("x\x00"))));
			p(codes(StringTools.trim(s("\x00x\x00"))));
			p(codes(StringTools.trim(s(" \t\r\n\x0B\x0Cx \t\r\n\x0B\x0C"))));
			p(codes(StringTools.ltrim(s("\x00 x"))));
			p(codes(StringTools.rtrim(s("x \x00"))));
			p(codes(StringTools.rtrim(s("x\x00 "))));
			p(codes(StringTools.trim(s("  "))));
			p(StringTools.isSpace(s("\x00"), 0));
			var f = StringTools.trim;
			p(codes(f(s(" y\x00 "))));
			var left = StringTools.ltrim;
			p(codes(left(s(" \x00y "))));
			var right = StringTools.rtrim;
			p(codes(right(s(" y\x00 "))));
		});
	}
}
