// Cases from the strings area of the 2026-11-29 compiler review that did not match the
// interpreter: indexOf with an empty needle past the end, split that drops empty parts,
// charCodeAt and iteration on a character outside the BMP, concatenation with null, and the
// text of a whole-number Float. All of them match now.
// Two cases moved to their own fixtures: toUpperCase of `ß` (string_case_mapping, an
// intentional difference) and StringTools.urlEncode of a space (string_url_encode_space, which matches since the urlEncode fix).
// Each case runs in a helper that catches an exception, so one failure does not hide the
// next case.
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
		t("indexOf", () -> {
			var a = s("abcabc");
			p(a.indexOf("c"));
			p(a.indexOf("c", 3));
			p(a.indexOf("z"));
			p(a.indexOf(""));
			p(a.indexOf("", 3));
			p(a.indexOf("", 10));
			p(a.indexOf("a", -1));
			p(a.lastIndexOf("a"));
			p(a.lastIndexOf("a", 2));
			p(a.lastIndexOf("c", 0));
			p(a.lastIndexOf(""));
			p(a.indexOf("bc", 2));
			p(a.indexOf("a", 100));
		});
		t("split", () -> {
			p(s("a,b,,c").split(","));
			p(s("abc").split(""));
			p(s("").split(","));
			p(s("").split(""));
			p(s("a,b").split(",").length);
			p(s(",a,").split(","));
			p(s("a--b--c").split("--"));
			p(s("aaa").split("a"));
			p(s("a b  c").split(" "));
		});
		t("case", () -> {
			p(s("Hello").toUpperCase());
			p(s("Hello").toLowerCase());
			p(s("é").toUpperCase());
		});
		t("utf16", () -> {
			var e = s("a😀b");
			p(e.length);
			p(e.charCodeAt(1));
			p(e.charCodeAt(2));
			p(e.charCodeAt(3));
			p(e.indexOf("b"));
			p(e.substr(3));
			p(e.split("").length);
			p(s("héllo").length);
			p(s("héllo").charCodeAt(1));
			p(s("héllo").indexOf("l"));
			p(s("日本語").length);
			p(s("日本語").substr(1, 1));
			p(s("𝄞").length);
			p(e.lastIndexOf("b"));
			p(e.substring(0, 1) + e.substring(3));
		});
		t("nullcat", () -> {
			var n:String = null;
			p("a" + n);
			p(n + "b");
			p("" + n);
			var i:Null<Int> = null;
			p("i=" + i);
			var d:Dynamic = null;
			p("d=" + d);
			p('v=$n');
			var arr:Array<Int> = null;
			p("arr=" + arr);
			var sb = new StringBuf();
			sb.add(n);
			sb.add(1);
			sb.add(1.5);
			sb.add(true);
			sb.addChar(65);
			sb.addSub("hello", 1, 2);
			p(sb.toString());
			p(sb.length);
		});
		t("concat", () -> {
			p("a" + 1);
			p(1 + "a");
			p("a" + 1.5);
			p("a" + true);
			p("a" + [1, 2]);
			p(1 + 2 + "a" + 1 + 2);
			p("x" + (1 + 2));
			p("f" + 2.0);
			var c = "x";
			c += 1;
			c += null;
			c += 2.5;
			p(c);
		});
		t("tools", () -> {
			p(StringTools.trim("  x  "));
			p(StringTools.ltrim("  x  ") + "|");
			p(StringTools.rtrim("  x  ") + "|");
			p(StringTools.lpad("5", "0", 3));
			p(StringTools.rpad("5", "ab", 4));
			p(StringTools.replace("aXbXc", "X", "--"));
			p(StringTools.replace("aaa", "", "-"));
			p(StringTools.startsWith("hello", "he"));
			p(StringTools.endsWith("hello", "lo"));
			p(StringTools.contains("hello", "ell"));
			p(StringTools.isSpace(" a", 0));
			p(StringTools.htmlEscape("<a href=\"x\">&'</a>", true));
			p(StringTools.htmlUnescape("&lt;&amp;&gt;&quot;&#039;"));
			p(StringTools.urlEncode("a&c/d?é"));
			p(StringTools.urlDecode("a%20b+c"));
			p(StringTools.replace("a.b.c", ".", "\\"));
			p(StringTools.replace("a$b", "$", "\\1"));
		});
		t("iter", () -> {
			var out = [];
			for (i in 0...s("a😀").length)
				out.push(s("a😀").charCodeAt(i));
			p(out);
			var cs = [for (c in new haxe.iterators.StringIterator("ab")) c];
			p(cs);
			p(StringTools.iterator("ab").hasNext());
		});
	}
}
