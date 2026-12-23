package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import reflaxe.ruby.ast.RubyStringLiteral;

/**
	Writes the literal text of a view into ERB, so that no text becomes Ruby.

	In most elements `<%` becomes `&lt;%`, and the browser shows `<%`
	(`RubyStringLiteral.neutralizeErbInMarkupText`). The browser does not decode
	character references in a raw-text element such as `<script>`, so `&lt;%`
	there changes the script. In these elements ERB itself must print the text:

	- `<% ... %>` becomes the ERB literal `<%% ... %>`.
	- `<%` without its own `%>` in the text becomes `<%= raw("<%") %>`. Rails
	  (Erubi) ends an ERB literal at the next `%>`, so `<%%` would take the next
	  live tag of the view as text. Ruby's own ERB ends it at once, so a `<%`
	  inside a literal would be live there.
	- `<` at the end of a text becomes `<%= raw("<") %>`, because the next node
	  can start with `%`.

	Only text that is known at compile time comes here. The rule for values in a
	script is in `RailsTemplateSinkPolicy`, and it does not depend on this text.
**/
class RailsTemplateLiteralText {
	/** The elements whose text a browser does not decode. `<textarea>` and `<title>` are not here: it decodes theirs. **/
	static final RAW_TEXT_ELEMENTS = ["script", "style", "xmp", "iframe", "noembed", "noframes", "plaintext"];

	/** What Rails reads as a strict-locals comment: up to a `)` on the same line in 7.x, and up to a `)` at the end of a line or tag in 8.1. **/
	static final STRICT_LOCALS = ~/#\s+locals:\s+\((.*\)|[\s\S]*?\)(\s*-?%>|[ \t]*[\r\n]|\s*$))/;

	/** The raw-text elements whose content is only text in HHX, with `<if>`, `<for>`, and fragments around it. **/
	static final CODE_ELEMENTS = ["script", "style"];

	/** True for an element whose text the browser reads as written. HTML names have no case. **/
	public static function isRawTextElement(name:String):Bool {
		return RAW_TEXT_ELEMENTS.contains(name.toLowerCase());
	}

	/** True for `<script>` and `<style>`, where `<` starts a tag only before a name, `/`, `>`, or `!--`: `if (a < b)`. **/
	public static function isCodeElement(name:String):Bool {
		return CODE_ELEMENTS.contains(name.toLowerCase());
	}

	/** The ERB for the static text `value`. `rawText` is true inside a raw-text element. **/
	public static function erb(value:String, rawText:Bool):String {
		if (!rawText) {
			return RubyStringLiteral.neutralizeErbInMarkupText(value);
		}
		var out = new StringBuf();
		var at = 0;
		var open = value.indexOf("<%");
		while (open != -1) {
			var close = value.indexOf("%>", open + 2);
			var inner = value.indexOf("<%", open + 2);
			if (inner != -1 && inner < close) {
				close = -1;
			}
			out.add(value.substring(at, open));
			at = close == -1 ? open + 2 : close + 2;
			out.add(close == -1 ? printed("<%") : "<%%" + value.substring(open + 2, at));
			open = value.indexOf("<%", at);
		}
		var rest = value.substr(at);
		out.add(StringTools.endsWith(rest, "<") ? rest.substr(0, rest.length - 1) + printed("<") : rest);
		return out.toString();
	}

	/**
		Returns the ERB of one view, or reports text that Rails reads as a
		strict-locals comment.

		Rails looks for `# locals: (...)` in the whole source of a template, not
		only in `<%# ... %>`. It writes the part in the parentheses into the Ruby
		method of the template, so a default value in the text runs as Ruby.
	**/
	public static function checked(erb:String, pos:Position):String {
		if (STRICT_LOCALS.match(erb)) {
			Context.error("This view contains the text \"# locals: (...)\". Rails reads that text as a strict-locals comment in every place of a template "
				+
				"and runs the part in the parentheses as Ruby. Write the text without the space (\"#locals: (...)\"), or in markup with a character reference (\"&#35; locals: (...)\").",
				pos);
		}
		return erb;
	}

	static function printed(text:String):String {
		return "<%= raw(" + RubyStringLiteral.quote(text) + ") %>";
	}
}
#end
