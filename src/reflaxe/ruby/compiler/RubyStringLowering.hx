package reflaxe.ruby.compiler;

import reflaxe.ruby.ast.RubyAST.RubyCallArgument;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;

/**
	Owns structural Ruby shapes for Haxe String operations that have no single
	native Ruby call.

	The shapes are built from already-lowered operands, so no operand is printed
	and embedded again, and every work value gets its name from the caller's
	local allocator. A fixed name such as `out` would overwrite a user local with
	the same name, because a Ruby `begin` block shares the scope of its method.
**/
class RubyStringLowering {
	/**
		Builds `StringTools.htmlEscape(value, quotes)`.

		`&`, `<`, and `>` are always replaced. Quotes are replaced only when
		`quotes` is true, so a literal flag selects the chain at compile time. A
		flag that is not a literal is tested at run time, after the value, on a
		bound work value.
	**/
	public static function htmlEscape(value:RubyExpr, quotes:Null<RubyExpr>, allocate:String->String):RubyExpr {
		var escaped = replaceEach(RubyMember(value, "to_s"), [["&", "&amp;"], ["<", "&lt;"], [">", "&gt;"]]);
		return switch (quotes) {
			case null | RubyBool(false):
				escaped;
			case RubyBool(true):
				escapeQuotes(escaped);
			case _:
				var work = RubyLocal(allocate("escaped_html"));
				RubyBegin([
					RubyAssign(work, escaped),
					RubyExprStatement(RubyConditional(quotes, escapeQuotes(work), work))
				]);
		}
	}

	/**
		Builds `StringTools.trim`, `ltrim`, or `rtrim`.

		Haxe removes exactly the characters 9 to 13 and the space. Ruby `strip`,
		`lstrip`, and `rstrip` also remove NUL, so `"x\x00".strip` loses a
		character that Haxe keeps.

		`ruby_first` keeps the Ruby methods: the Ruby convention wins there. With
		`exact` (the `portable` profile) the anchored patterns name the Haxe set.
		See docs/profiles.md, "Text Output And Trimming".
	**/
	public static function trim(value:RubyExpr, left:Bool, right:Bool, exact:Bool):RubyExpr {
		if (!exact) {
			return RubyCall(value, left && right ? "strip" : (left ? "lstrip" : "rstrip"), []);
		}
		var space = "[\\t-\\r ]+";
		return if (left && right) {
			RubyCall(value, "gsub", [RubyRegexp("\\A" + space + "|" + space + "\\z"), RubyString("")]);
		} else {
			RubyCall(value, "sub", [RubyRegexp(left ? "\\A" + space : space + "\\z"), RubyString("")]);
		}
	}

	/**
		Builds `StringTools.urlEncode(value)`.

		Haxe keeps only letters, digits, `-`, `_`, and `.`, and writes every
		other byte of the UTF-8 text as `%XX`. Ruby
		`URI.encode_www_form_component` has the same set with two exceptions: it
		writes a space as `+` and keeps `*`. Its output has no other `+` or `*`
		(a `+` in the input is `%2B`), so the two replacements are exact.
	**/
	public static function urlEncode(value:RubyExpr):RubyExpr {
		var formEncoded = RubyCall(RubyConstantPath("URI"), "encode_www_form_component", [RubyMember(value, "to_s")]);
		return replaceEach(formEncoded, [["+", "%20"], ["*", "%2A"]]);
	}

	/**
		Builds `StringTools.urlDecode(value)`.

		Haxe drops a `%` that is not followed by two hexadecimal digits and keeps
		the text after it (`"%zz"` gives `"zz"`). The malformed `%` characters are
		removed first, then `URI.decode_www_form_component` decodes `+` and `%XX`.
		It needs only the `uri` library: Ruby 4.0 removed the `cgi` library that
		`CGI.unescape` came from, and `cgi/escape` alone cannot run `CGI.unescape`
		on Ruby 3.3.
	**/
	public static function urlDecode(value:RubyExpr):RubyExpr {
		var wellFormed = RubyCall(RubyMember(value, "to_s"), "gsub", [RubyRegexp("%(?!\\h\\h)"), RubyString("")]);
		return RubyCall(RubyConstantPath("URI"), "decode_www_form_component", [wellFormed]);
	}

	/**
		Replaces every occurrence of a non-empty literal `needle` with the literal
		`by`, as Haxe `StringTools.replace` does. A String pattern makes `gsub`
		match the text literally. A replacement String would read `\1`, `\0`,
		`\&` and `\\` as match references, so a `by` that holds a backslash is
		given as the value of a block, which Ruby inserts as it is.
	**/
	public static function replaceLiteral(value:RubyExpr, needle:String, by:String):RubyExpr {
		if (by.indexOf("\\") == -1) {
			return RubyCall(value, "gsub", [RubyString(needle), RubyString(by)]);
		}
		return RubyCallableCall(value, "gsub", [RubyPositionalArgument(RubyString(needle))], {args: [], body: [RubyExprStatement(RubyString(by))]});
	}

	static function escapeQuotes(value:RubyExpr):RubyExpr {
		return replaceEach(value, [["\"", "&quot;"], ["'", "&#039;"]]);
	}

	/** Chains `gsub(text, replacement)` calls; a String pattern matches literally. **/
	static function replaceEach(value:RubyExpr, pairs:Array<Array<String>>):RubyExpr {
		var result = value;
		for (pair in pairs) {
			result = RubyCall(result, "gsub", [RubyString(pair[0]), RubyString(pair[1])]);
		}
		return result;
	}
}
