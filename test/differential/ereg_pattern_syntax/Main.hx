// Pattern syntax that Ruby reads in another way than the other Haxe targets:
// options in the pattern, named groups, and `[` or `&&` in a class.
class Main {
	static function t(pattern:String, options:String, subject:String, groups:Int = 0):Void {
		var expression = new EReg(pattern, options);
		var result = "no";
		if (expression.match(subject)) {
			var pos = expression.matchedPos();
			result = pos.pos + "+" + pos.len;
			for (group in 1...groups + 1) {
				result += "," + expression.matched(group);
			}
		}
		Sys.println(pattern + " /" + options + " " + haxe.Json.stringify(subject) + " " + result);
	}

	static function main() {
		// `(?m)` selects the anchors and not the dot.
		t("(?m)^b$", "", "a\nb\nc");
		t("(?m)a.b", "", "a\nb");
		t("(?m)^b$", "m", "a\nb\nc");
		t("(?-m)^b", "m", "a\nb");
		t("(?m:^b$)", "", "a\nb\nc");
		t("(?m:^b)$", "", "a\nb\nc");
		t("(?:(?m)^b)$", "", "a\nb");
		t("(?:(?m)a|^b)", "", "x\nb");
		t("(?:(?m)a)|^b", "", "x\nb");
		// `(?s)` is the dot.
		t("(?s)a.b", "", "a\nb");
		t("(?s)a.b", "s", "a\nb");
		t("(?-s)a.b", "s", "a\nb");
		t("(?s:a.)b.", "", "a\nb\n");
		t("(?s-m:a.b)", "", "a\nb");
		t("(?im)^B$", "", "a\nb\nc");
		t("(?ms)^b.c", "", "a\nb\nc");
		t("(?i-s)A.", "s", "a\n");
		// An option reaches the later branches, and ends with its group.
		t("a(?i)b|c", "", "C");
		t("a(?i)b|c", "", "aB");
		t("a(?i)b|c", "", "Ab");
		t("((?i)a|b)c", "", "Bc", 1);
		t("((?i)a|b)c", "", "bC", 1);
		t("(?i:a)b", "", "AB");
		t("(?<=(?i)a)b", "", "Ab");
		// Comments and spaces.
		t("(?x) a b # (c", "", "ab");
		t("(?x: a # )\n b ) c", "", "ab c");
		t("a(?#(note)b", "", "ab");
		t("[(?m)]^b", "", "a\nb");
		// A named group does not take the number of a plain one.
		t("(?<year>\\d+)-(\\d+)", "", "on 2024-05", 2);
		t("(?P<year>\\d+)-(\\d+)", "", "on 2024-05", 2);
		t("(?'year'\\d+)-(\\d+)", "", "on 2024-05", 2);
		t("(\\d+)-(?<month>\\d+)", "", "on 2024-05", 2);
		t("(?<a>x)(?:y)(?<b>z)", "", "xyz", 2);
		t("(o)(?<x>.)\\k<x>", "", "oaa", 2);
		t("(o)(?<x>.)\\k{x}", "", "oaa", 2);
		t("(o)(?P<x>.)(?P=x)", "", "oaa", 2);
		t("(o)(?<x>.)\\2", "", "oaa", 2);
		t("(o)(?<x>.)\\g{x}", "", "oaa", 2);
		t("(o)(.)\\g{2}", "", "oaa", 2);
		t("(o)(.)\\g{-1}", "", "oaa", 2);
		t("(o)(.)\\g2", "", "oaa", 2);
		// Brackets and `&&` are characters of a class.
		t("[[]", "", "a[");
		t("[[(]+", "", "x([[");
		t("[^[]", "", "[a");
		t("[a[b]+", "", "-a[b");
		t("[\\w[\\]]+", "", "a[b]");
		t("[a&&b]", "", "&");
		t("[a&&b]", "", "a");
		t("[[:alpha:][]+", "", "1a[");
		t("[]a]", "", "]");
		t("[^]a]", "", "]b");
		// Escapes.
		t("\\QaA.\\E+", "", "aA...");
		t("\\Qa.b", "", "axb a.b");
		t("\\x{41}[\\x{1F600}-\\x{1F64F}]", "", "A😀");
		t("\\pL+", "", "1é");
		t("[\\pL1]+", "", "é1");
		t("\\N", "", "\nb");
		// Ordinary patterns.
		t("^a|b$", "", "x\nb");
		t("\\^\\$[$^]", "", "^$^");
		t("(a)?(b)", "", "b", 2);
		t("(?=a)a(?!b)", "", "aba");
		Sys.println(~/(?m)^./g.replace("ab\ncd", "X"));
		Sys.println(~/(?<first>\w+) (\w+)/.replace("ab cd", "$2 $1"));
		Sys.println(~/[[\]]/g.split("a[b]c"));
	}
}
