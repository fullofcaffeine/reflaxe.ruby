// Area fixture: String methods that agree with the interpreter (substr, substring, charAt, comparison, escapes, interpolation, EReg). Each case here matches the interpreter under both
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

	static function s(x:String):String
		return x;

	static function main() {
		t("substr", () -> {
			var a = s("hello world");
			p(a.substr(0, 5));
			p(a.substr(6));
			p(a.substr(-5));
			p(a.substr(-5, 2));
			p(a.substr(3, 0));
			p(a.substr(3, -1));
			p(a.substr(100));
			p(a.substr(-100, 3));
			p(a.substr(2, 100));
			p("[" + a.substr(11) + "]");
		});
		t("substring", () -> {
			var a = s("hello world");
			p(a.substring(0, 5));
			p(a.substring(6));
			p(a.substring(5, 0));
			p(a.substring(-3, 2));
			p(a.substring(3, 100));
			p(a.substring(100, 200) == "");
			p(a.substring(4, 4) == "");
			p(a.substring(8, 2));
		});
		t("charAt", () -> {
			var a = s("abc");
			p(a.charAt(0));
			p(a.charAt(3) == "");
			p(a.charAt(-1) == "");
			p(a.charCodeAt(1));
			p(a.charCodeAt(3));
			p(a.charCodeAt(-1));
			p(StringTools.fastCodeAt(a, 2));
			p("a".code);
		});
		t("interp", () -> {
			var x = 5;
			p("#{x}");
			p('#{x}');
			p("a#{1+1}b");
			p('$x#{x}');
			p("#$x #@y");
			p('${x}#{');
			var h = "#";
			p(h + "{x}");
			p("#{" + x + "}");
		});
		t("escapes", () -> {
			p("tab\there");
			p("nl\\n");
			p("q\"q");
			p('s\'s');
			p("back\\slash");
			p("\x41B\u{1F600}");
			p("nul:" + "a\x00b".length);
			p("\r\n".length);
			p("e\\");
			p('$$x');
			p("\\#{x}");
			p("%s %d");
			p("`ls`");
			p("a\\\"b");
		});
		t("compare", () -> {
			p(s("a") < s("b"));
			p(s("abc") < s("abd"));
			p(s("B") < s("a"));
			p(s("a") == s("a"));
			p(s("a") != s("b"));
			p(s("10") < s("9"));
			p(Reflect.compare("a", "b"));
			p(s("") < s("a"));
		});
		t("fromChar", () -> {
			p(String.fromCharCode(65));
			p(String.fromCharCode(0x1F600).length);
			p(String.fromCharCode(233));
			p(Std.string(123).length);
			p(Std.string(null));
			p(Std.string(true));
			p(Std.string("s"));
			p(Std.string(([1, "a", null, 2.5, true] : Array<Dynamic>)));
		});
		t("ereg", () -> {
			var r = ~/(\d+)-(\d+)/;
			p(r.match("ab 12-34 cd"));
			p(r.matched(0));
			p(r.matched(1));
			p(r.matched(2));
			p(r.matchedLeft());
			p(r.matchedRight());
			p(r.matchedPos().pos + ":" + r.matchedPos().len);
			p(~/a/g.replace("banana", "o"));
			p(~/(a)(n)/g.replace("banana", "$2$1"));
			p(~/,/g.split("a,b,c"));
			p(~/x/.match("abc"));
			p(~/A/i.match("abc"));
			p(~/b+/g.map("abbbcb", m -> "[" + m.matched(0) + "]"));
			p(~/^b/m.match("a\nb"));
			p(~/a.c/s.match("a\nc"));
			p(~/\$/.replace("a$b", "$$"));
			p(~/(x)?y/.match("y"));
		});
		t("multiline", () -> {
			var m = "line1\nline2";
			p(m.length);
			p(m.split("\n").length);
		});
		t("unicode-esc", () -> {
			p("é".length);
			p("é" == "é");
			p("é".length);
			p(s("ab").charAt(1).toUpperCase());
			p(s("x") + String.fromCharCode(10) + s("y"));
		});
		t("numstr", () -> {
			p(Std.string(1) + Std.string(2));
			p("" + 1 + 2);
			p(Std.parseInt("7") + 1);
			p("5" + 5);
			p('${1 + 1}${"a"}');
			p('${[1, 2].length}');
			p('a${if (true) "t" else "f"}b');
		});
		t("frozen", () -> {
			var a = s("abc");
			var b = a;
			b += "d";
			p(a);
			p(b);
			var lit = "lit";
			var l2 = lit;
			l2 += "x";
			p(lit);
		});
	}
}
