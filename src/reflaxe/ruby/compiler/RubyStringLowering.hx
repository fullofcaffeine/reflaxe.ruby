package reflaxe.ruby.compiler;

import reflaxe.ruby.ast.RubyAST.RubyExpr;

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
