// Checks the EReg anchors. Without the m flag, ^ and $ match only at the string bounds ($ also before one final newline); Ruby's ^ and $ match at every line. Covers match, replace, split and map with
// and without m, an escaped \^ and \$, ^ and $ inside a character class, a pattern built at run time, and matchSub, which must search from pos in the whole string so that ^ does not match at pos. From
// haxe_ruby-jlqg.23.
class Main {
	static function ret<T>(v:T):T {
		return v;
	}

	static function p(label:String, v:Dynamic) {
		Sys.println(label + " " + Std.string(v));
	}

	static function pos(r:EReg):String {
		var at = r.matchedPos();
		return at.pos + "+" + at.len;
	}

	static function m(label:String, r:EReg, s:String) {
		var ok = r.match(s);
		p(label, ok ? "T pos="
			+ r.matchedPos().pos
			+ " len="
			+ r.matchedPos().len
			+ " ["
			+ StringTools.replace(r.matched(0), "\n", "\\n")
			+ "]" : "F");
	}

	static function main() {
		var ml = ret("a\nb\nc");
		m("1", ~/^b$/, ml);
		m("2", ~/^b$/m, ml);
		m("3", ~/^a/, ml);
		m("4", ~/c$/, ml);
		m("5", ~/a$/, ml);
		m("6", ~/b$/, ret("ab\n"));
		m("7", ~/b$/, ret("ab\n\n"));
		m("8", ~/b\n$/, ret("ab\n"));
		m("9", ~/$/, ret("ab\n"));
		m("10", ~/^$/, ret(""));
		m("11", ~/^$/, ret("\n"));
		m("12", ~/^$/m, ret("a\n"));
		m("13", ~/[^a]$/, ml);
		m("14", ~/[$^]b/, ret("a$b\n^b"));
		m("15", ~/\^b|\$c/, ret("x^b"));
		m("16", ~/\\$/, ret("a\\"));
		m("17", ~/\\^b/, ret("\\b"));
		m("18", ~/(^|,)b(,|$)/, ret("a,b,c"));
		m("19", ~/(^|,)b(,|$)/, ml);
		m("20", ~/[]^$]x/, ret("a$x"));
		m("21", ~/[^]$]x$/, ret("ax"));
		m("22", ~/[[:alpha:]$]+$/, ret("ab$\nq"));
		m("23", new EReg("^" + ret("b") + "$", ""), ml);
		m("24", new EReg("^" + ret("b") + "$", "m"), ml);
		m("25", new EReg("^B$", "im"), ml);
		m("26", new EReg("^B$", "i"), ml);
		m("27", ~/a.b/, ret("a\nb"));
		m("28", ~/a.b/s, ret("a\nb"));
		m("29", ~/^c$/gm, ml);
		m("30", ~/^$/m, ret("a\n"));
		m("31", ~/x^/m, ret("ax\n"));
		m("32", ~/\n^/m, ret("ax\n"));
		m("33", ~/\n^/m, ret("ax\nb"));
		p("r1", StringTools.replace(~/$/.replace(ret("line1\nline2"), "-"), "\n", "|"));
		p("r2", StringTools.replace(~/$/g.replace(ret("line1\nline2\n"), "-"), "\n", "|"));
		p("r3", StringTools.replace(~/^/g.replace(ml, ">"), "\n", "|"));
		p("r4", StringTools.replace(~/^/gm.replace(ml, ">"), "\n", "|"));
		p("r5", StringTools.replace(~/$/gm.replace(ml, "<"), "\n", "|"));
		p("r6", StringTools.replace(~/^/gm.replace(ret("a\n"), ">"), "\n", "|"));
		p("s1", ~/^b/g.split(ml).length);
		p("s2", ~/^b/gm.split(ml).length);
		p("mp1", StringTools.replace(~/^./g.map(ml, e -> e.matched(0).toUpperCase()), "\n", "|"));
		p("mp2", StringTools.replace(~/^./gm.map(ml, e -> e.matched(0).toUpperCase()), "\n", "|"));
		var r = ~/^abc/;
		p("ms1", r.matchSub(ret("abcabcabc"), 3));
		p("ms2", r.matchSub(ret("abcabcabc"), 0));
		var r2 = ~/abc$/;
		p("ms3", r2.matchSub(ret("abcabcabc"), 0, 6));
		p("ms3p", pos(r2));
		p("ms3r", r2.matchedRight());
		p("ms3l", r2.matchedLeft());
		var r3 = ~/b(c)/;
		p("ms4", r3.matchSub(ret("abcabcabc"), 2));
		p("ms4p", pos(r3));
		p("ms4l", r3.matchedLeft());
		p("ms4r", r3.matchedRight());
		p("ms5", r3.matchSub(ret("abcabcabc"), 2, 3));
		p("ms6", r3.matchSub(ret("abcabcabc"), 2, 4));
		p("ms6p", pos(r3));
		var r4 = ~/(?<=c)a/;
		p("ms7", r4.matchSub(ret("abcabcabc"), 3));
		var r5 = ~/^b/m;
		p("ms8", r5.matchSub(ret("a\nb"), 2));
		p("ms9", (~/\bb/).matchSub(ret("ab b"), 1));
		p("ms9p", (~/c$/).matchSub(ret("abcabc"), 0, 3));
	}
}
