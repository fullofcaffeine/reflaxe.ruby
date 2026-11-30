package reflaxe.ruby.ast;

/**
	The one Ruby double-quoted string-literal escaper for generated code.

	Why this exists: a Haxe string literal is inert text. Ruby double-quoted
	strings are not: `#{...}`, `#@ivar` and `#$global` interpolate, so a Haxe
	literal such as `"#{`id`}"` became live Ruby (a shell command at render time)
	wherever a hand-rolled quoter escaped only `\` and `"`. Every emitter that
	prints a Ruby string literal must call `quote` so the Ruby value is always
	byte-for-byte the Haxe value.

	What it escapes: backslash, double quote, newline, carriage return, tab and
	the three interpolation prefixes. An ordinary `#` stays unescaped so the
	output remains idiomatic Ruby.

	ERB tags: Rails (Erubi) and Ruby's stdlib ERB both end a `<% ... %>` tag at
	the first `%>`, including one inside a Ruby string literal. While
	`withErbTagSafety` runs, `quote` also writes `%>` as `%\>`. Ruby reads `\>`
	in a double-quoted string as a plain `>`, so the value does not change, and
	the template scanner no longer sees a tag terminator. The scope covers the
	AST printer too, because both paths call this function.
**/
class RubyStringLiteral {
	static var erbTagDepth = 0;

	/** Returns `value` as a Ruby double-quoted literal with no live interpolation. **/
	public static function quote(value:String):String {
		var escaped = value == null ? "" : value;
		escaped = StringTools.replace(escaped, "\\", "\\\\");
		escaped = StringTools.replace(escaped, "\"", "\\\"");
		escaped = StringTools.replace(escaped, "\n", "\\n");
		escaped = StringTools.replace(escaped, "\r", "\\r");
		escaped = StringTools.replace(escaped, "\t", "\\t");
		// Ruby interpolates all three forms inside double-quoted strings. Escape
		// only those prefixes so ordinary `#` characters remain idiomatic.
		escaped = StringTools.replace(escaped, "#{", "\\#{");
		escaped = StringTools.replace(escaped, "#@", "\\#@");
		escaped = StringTools.replace(escaped, "#" + "$", "\\#" + "$");
		if (erbTagDepth > 0) {
			escaped = StringTools.replace(escaped, "%>", "%\\>");
		}
		return "\"" + escaped + "\"";
	}

	/**
		Runs `emit` with ERB-tag-safe quoting. Use it around every lowering whose
		Ruby output is placed inside `<% ... %>` tags.
	**/
	public static function withErbTagSafety<T>(emit:() -> T):T {
		erbTagDepth++;
		try {
			var result = emit();
			erbTagDepth--;
			return result;
		} catch (error:haxe.Exception) {
			erbTagDepth--;
			throw error;
		}
	}

	/** True while Ruby literals are being printed for an ERB tag. **/
	public static function inErbTag():Bool {
		return erbTagDepth > 0;
	}

	/**
		Diagnostic for a `@:railsTemplateAst` method with a statement before its
		`return`. The emitted ERB contains only the returned markup, so the
		statement would be dropped and the template could not see its result.
	**/
	public static inline final TEMPLATE_AST_STATEMENT_ERROR = "@:railsTemplateAst method body must be a single `return` of HHX markup. "
		+ "This statement would be dropped from the generated ERB, so the template could not see its result. "
		+ "Inline the expression into the markup, pass the value as a typed local, or move it to a static view helper.";

	/**
		True when `value` can be written into ERB as an element or attribute
		name. A name is not escaped, so it must not be able to end the name:
		empty names, whitespace, quotes, `<`, `>`, `/` and `=` (the characters
		HTML forbids in attribute names) are rejected. HHX never produces such a
		name; this guards a hand-built `HtmlNode`/`HtmlAttr` value.
	**/
	public static function isSafeMarkupName(value:String):Bool {
		return value != null && value != "" && !~/[\s"'<>\/=]/.match(value);
	}

	/**
		Prints a compile-time-known attribute value as a quoted HTML attribute.
		The value is template text, so it is HTML-escaped and never Ruby-quoted:
		a Ruby escape such as `\"` would end the attribute early.
	**/
	public static function quoteHtmlAttr(value:String, markupSource:Bool):String {
		return "\"" + escapeHtmlAttribute(value, markupSource) + "\"";
	}

	/**
		Escapes a Haxe string value for a double-quoted HTML attribute in emitted
		ERB. `&`, `"`, `<` and `>` become character references, so the value
		cannot close the attribute, open a tag, or start an ERB tag (`<%` becomes
		`&lt;%`). The browser decodes the result back to the original value.

		`preserveCharacterReferences` is for values that the author wrote as HHX
		markup source (`alt="Tom &amp; Jerry"`): a well-formed character reference
		keeps its `&`, as Rails `escape_once` does. Values that come from a Haxe
		string expression are plain text and must pass `false`.
	**/
	public static function escapeHtmlAttribute(value:String, preserveCharacterReferences:Bool):String {
		var text = value == null ? "" : value;
		var out = new StringBuf();
		var i = 0;
		while (i < text.length) {
			var ch = text.charAt(i);
			switch (ch) {
				case "&":
					out.add(preserveCharacterReferences && startsCharacterReference(text, i) ? "&" : "&amp;");
				case "\"":
					out.add("&quot;");
				case "<":
					out.add("&lt;");
				case ">":
					out.add("&gt;");
				case _:
					out.add(ch);
			}
			i++;
		}
		return out.toString();
	}

	/**
		Makes HHX static text safe as ERB template text. Static text is markup
		source, so it stays as written, except that `<%` would start an ERB tag
		and run Ruby. It becomes `&lt;%`, which a browser shows as `<%`.
	**/
	public static function neutralizeErbInMarkupText(value:String):String {
		return StringTools.replace(value == null ? "" : value, "<%", "&lt;%");
	}

	static function startsCharacterReference(text:String, ampersandIndex:Int):Bool {
		return ~/^&([A-Za-z][A-Za-z0-9]*|#[0-9]+|#[xX][0-9A-Fa-f]+);/.match(text.substr(ampersandIndex, 40));
	}
}
