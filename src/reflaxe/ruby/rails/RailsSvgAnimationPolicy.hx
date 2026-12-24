package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;
import reflaxe.ruby.rails.RailsTemplateUrlShape.SCRIPT_SCHEMES;
import reflaxe.ruby.rails.RailsTemplateUrlShape.concatParts;
import reflaxe.ruby.rails.RailsTemplateUrlShape.isStringLike;
import reflaxe.ruby.rails.RailsTemplateUrlShape.normalize;
import reflaxe.ruby.rails.RailsTemplateUrlShape.startsWithAny;
import reflaxe.ruby.rails.RailsTemplateUrlShape.staticString;

/** Whether an SVG animation writes a URL. **/
enum SvgAnimationTarget {
	/** `attributeName` is `href`. **/
	Url;

	/** Only the running app knows `attributeName`, so it can be `href`. **/
	PossibleUrl;

	/** `attributeName` is another attribute, such as `opacity`. **/
	Other;
}

/** What is wrong with a `values` list of URLs. **/
enum SvgUrlListProblem {
	/** A String can add a URL to the list. **/
	OpenList;

	/** One URL of the source has a script scheme. **/
	ScriptUrl(scheme:String);
}

/**
	The rules of HHX for SVG animations that write a link.

	`<set attributeName="href" to="...">` and `<animate>` give the parent element
	another `href`. In an SVG `<a>`, a `javascript:` URL then runs as script when a
	person clicks. Chromium 151 does this for `to`, `from` and `values`. It ignores
	`by`, because a URL has no sum, and it ignores `<animateTransform>` and
	`<animateMotion>`, which write no URL.

	`RailsTemplateSinkPolicy` calls this module and reports the problems. `to` and
	`from` hold one URL and follow the rule of `href`. `values` is a list with `;`
	between the URLs. A `;` in a value starts the next URL, also after a safe start
	such as "/todos/", so no check of one URL is enough for it.
**/
class RailsSvgAnimationPolicy {
	/** Whether the animation writes a URL, from its `attributeName` value. **/
	public static function target(attributeName:Null<TypedExpr>):SvgAnimationTarget {
		if (attributeName == null) {
			return Other;
		}
		var names = possibleTexts(attributeName);
		if (names == null) {
			return PossibleUrl;
		}
		return Lambda.exists(names, name -> ["href", "xlink:href"].contains(normalize(name))) ? Url : Other;
	}

	/** The problem of a `values` list, or null. **/
	public static function listProblem(value:TypedExpr):Null<SvgUrlListProblem> {
		if (RailsTemplateUrlShape.isUncheckedUrl(value)) {
			return null;
		}
		for (part in concatParts(value)) {
			var texts = possibleTexts(part);
			if (texts == null) {
				// A number has no `;` and no scheme.
				if (isStringLike(part.t)) {
					return OpenList;
				}
				continue;
			}
			for (text in texts) {
				for (url in text.split(";")) {
					var scheme = startsWithAny(normalize(url), SCRIPT_SCHEMES);
					if (scheme != null) {
						return ScriptUrl(scheme);
					}
				}
			}
		}
		return null;
	}

	/** Each text that a literal, a constant, or a conditional of them can give, or null for another value. **/
	static function possibleTexts(value:TypedExpr):Null<Array<String>> {
		var text = staticString(value);
		if (text != null) {
			return [text];
		}
		return switch (unwrap(value).expr) {
			case TIf(_, whenTrue, whenFalse) if (whenFalse != null): var first = possibleTexts(whenTrue); var second = possibleTexts(whenFalse); first == null || second == null ? null : first.concat(second);
			case _: null;
		}
	}
}
#end
