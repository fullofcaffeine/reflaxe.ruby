// Checks StringTools.replace with a literal search text and a literal replacement, which the
// compiler emits as a plain `gsub` with a String pattern. Characters that a regular expression
// or a Ruby replacement string would read specially must stay literal. An empty search text and
// a replacement that is not a literal keep the general form. For bead haxe_ruby-d4ue.4.
class Main {
	static function text(value:String):String {
		return value;
	}

	static function main() {
		var subject = text("a.b*c(a)a\\1$&");
		Sys.println(StringTools.replace(subject, "a", "x"));
		Sys.println(StringTools.replace(subject, ".", "!"));
		Sys.println(StringTools.replace(subject, "*", "+"));
		Sys.println(StringTools.replace(subject, "(a)", "[$0]"));
		Sys.println(StringTools.replace(subject, "\\1", "one"));
		Sys.println(StringTools.replace(subject, "a", "\\1"));
		Sys.println(StringTools.replace(subject, "a", "\\0"));
		Sys.println(StringTools.replace(subject, "a", "\\\\"));
		Sys.println(StringTools.replace(subject, "a", "\\&"));
		Sys.println(StringTools.replace(subject, "a", "\\k<x>"));
		Sys.println(StringTools.replace(subject, "a", "&"));
		Sys.println(StringTools.replace(subject, "a", "$1"));
		Sys.println(StringTools.replace(subject, "a", ""));
		Sys.println(StringTools.replace(subject, "zz", "y"));
		Sys.println(StringTools.replace(text("aaa"), "aa", "b"));
		Sys.println(StringTools.replace(text("héllo wörld"), "ö", "o"));
		Sys.println(StringTools.replace(text("a\nb"), "\n", "\\n"));
		Sys.println(StringTools.replace("literal subject", "subject", "ok"));
		Sys.println(StringTools.replace(text("abc"), "", "-"));
		var replacement = text("\\1");
		Sys.println(StringTools.replace(subject, "a", replacement));
	}
}
