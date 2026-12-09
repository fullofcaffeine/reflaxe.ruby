package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;

/**
	Fail-closed policy for HTML sinks that ERB escaping does not protect.

	`<%= value %>` HTML-escapes `value`. That is the right escaping for element
	text and for ordinary attribute values, and the wrong one in these places:

	- script text: `<script>`/`<style>` bodies, `javascript_tag` content, and
	  inline `on*` handlers. The browser reads the value as code.
	- URL sinks: `href`, `src`, `action`, `formaction`, and the URL of
	  `link_to`/`button_to`/`form_with`. Rails does not check schemes, so an
	  escaped `javascript:` value still runs when the link is followed.
	- `highlight` with `sanitize: false`, which prints its text as HTML.
	- script sources: `<script src>` and `javascript_include_tag`. The browser
	  runs the file at that URL, so a scheme check is not enough.
	- other asset-helper sources (`image_tag`, `picture_tag`, `audio_tag`,
	  `video_tag`, `favicon_link_tag`, `preload_link_tag`) and the
	  `auto_discovery_link_tag` URL, which follow the URL rule.
	- `style` attributes (CSS), `srcdoc` (an HTML document), and
	  `srcset`/`imagesrcset` (a list of URLs).

	This service walks the typed `HtmlNode`/`HtmlAttr` tree of one
	`@:railsTemplateAst` body before `RubyCompiler` lowers it. It rejects a
	value at those sinks unless the compiler can see a literal, a shape that
	pins the URL scheme and origin (Rails route helper, literal prefix that a
	value cannot turn into `//host`), or one of the
	explicit trust abstracts in `rails.action_view`: `TrustedScript`, `SafeUrl`,
	`SafeCss`, and `SafeSrcset`. It never changes the tree and emits no Ruby.
**/
/** What the shape of a URL expression fixes; see `RailsTemplateSinkPolicy.urlShape`. **/
private enum UrlShape {
	Pinned;
	Unpinned;
	OpenOrigin(reason:String, pos:Position);
}

class RailsTemplateSinkPolicy {
	static final URL_ATTRIBUTES = [
		"href",
		"xlink:href",
		"src",
		"action",
		"formaction",
		"poster",
		"data",
		"cite",
		"background",
		"manifest",
		"ping"
	];
	static final SRCSET_ATTRIBUTES = ["srcset", "imagesrcset"];
	// Asset helpers whose source follows the URL rule. `javascript_include_tag`
	// is not here: its source is a script source.
	static final URL_SOURCE_HELPERS = [
		"ImageTag" => "image_tag",
		"PictureTag" => "picture_tag",
		"FaviconLinkTag" => "favicon_link_tag",
		"PreloadLinkTag" => "preload_link_tag",
		"AudioTag" => "audio_tag",
		"VideoTag" => "video_tag"
	];
	static final SCRIPT_SCHEMES = ["javascript:", "vbscript:"];
	static final DYNAMIC_DENIED_SCHEMES = ["javascript:", "vbscript:", "data:"];
	// Structural nodes that may sit between a raw-text element and its literal
	// text. Every other node prints ERB output or markup into the script body.
	static final RAW_TEXT_STRUCTURE = ["Text", "Fragment", "If", "For"];

	/**
		Validates one template body and returns it unchanged, so the compiler can
		wrap the node it is about to lower. A null body is passed through; the
		caller reports that case itself.
	**/
	public static function checked(node:Null<TypedExpr>):Null<TypedExpr> {
		if (node != null) {
			walk(node, null);
		}
		return node;
	}

	/**
		`rawText` is the enclosing `<script>`/`<style>` element name, or null
		outside one. The walk is generic over `TypedExpr` so nodes nested in
		conditions, loops, components, or hand-built arrays are all visited.
	**/
	static function walk(expr:TypedExpr, rawText:Null<String>):Void {
		switch (expr.expr) {
			case TCall(fn, params):
				var nodeName = ctorName(fn, "HtmlNode");
				if (nodeName != null) {
					visitNode(nodeName, params, expr, rawText);
					return;
				}
				var attrName = ctorName(fn, "HtmlAttr");
				if (attrName != null) {
					visitAttr(attrName, params, rawText);
					return;
				}
				if (rawText != null && isHtmlNodeType(expr.t)) {
					rejectRawTextNode(rawText, expr);
					return;
				}
			case TField(_, FEnum(_, _)) if (rawText != null && ctorName(expr, "HtmlNode") != null):
				rejectRawTextNode(rawText, expr);
				return;
			case _:
		}
		TypedExprTools.iter(expr, child -> walk(child, rawText));
	}

	static function visitNode(name:String, params:Array<TypedExpr>, node:TypedExpr, rawText:Null<String>):Void {
		if (rawText != null && RAW_TEXT_STRUCTURE.indexOf(name) == -1) {
			rejectRawTextNode(rawText, node);
			return;
		}
		var childRawText = rawText;
		// Not a sink rule: this walk is the one place that sees every node with
		// its constructor name, so the label rule can name the tag.
		RailsTemplateRefPolicy.checkLabel(name, params);
		switch (name) {
			case "Element" if (params.length == 3):
				var elementName = staticString(params[0]);
				var lowered = elementName == null ? "" : elementName.toLowerCase();
				if (lowered == "script" || lowered == "style") {
					childRawText = lowered;
				}
			case "JavascriptTag" if (params.length == 2):
				requireScript(params[0], "<javascript_tag> content", "Rails prints javascript_tag content without escaping");
			case "JavascriptIncludeTag" if (params.length == 2):
				requireScriptSource(params[0], "<javascript_include_tag> source");
			case "AutoDiscoveryLinkTag" if (params.length == 3):
				requireUrl(params[1], "<auto_discovery_link_tag> url");
			case helper if (params.length == 2 && URL_SOURCE_HELPERS.exists(helper)):
				requireUrl(params[0], "<" + URL_SOURCE_HELPERS.get(helper) + "> source");
			case "LinkTo" | "ButtonTo" if (params.length == 3):
				requireUrl(params[1], "<" + helperTagName(name) + "> url");
			case "LinkToBlock" | "ButtonToBlock" | "FormWith" if (params.length >= 3):
				requireUrl(params[0], "<" + helperTagName(name) + "> url");
			case "FormWithModel" if (params.length >= 2):
				requireUrl(params[1], "<form_with> url");
			case "Highlight" if (params.length == 4):
				requireSanitizedHighlight(params[0], params[3]);
			case _:
		}
		for (param in params) {
			walk(param, childRawText);
		}
	}

	static function helperTagName(nodeName:String):String {
		return switch (nodeName) {
			case "LinkTo" | "LinkToBlock": "link_to";
			case "ButtonTo" | "ButtonToBlock": "button_to";
			case _: "form_with";
		}
	}

	static function rejectRawTextNode(rawText:String, node:TypedExpr):Void {
		var language = rawText == "script" ? "JavaScript" : "CSS";
		var alternatives = rawText == "script" ? "Pass data through a data-* attribute, load a file with <javascript_include_tag>, or use <javascript_tag content=${TrustedScript.unchecked(...)}> as the explicit escape hatch." : "Write the rule as literal CSS, load a file with <stylesheet_link_tag>, or set a style=\"...\" attribute on the element.";
		Context.error('Rails HHX <$rawText> body accepts literal text only: $${...} and helper tags are HTML-escaped by ERB, which is the wrong escaping for $language. $alternatives',
			node.pos);
	}

	/**
		`rawText` is "script" for the attributes of a `<script>` element, where
		`src` names code that the browser runs.
	**/
	static function visitAttr(kind:String, params:Array<TypedExpr>, rawText:Null<String>):Void {
		if (params.length != 2 || (kind != "Static" && kind != "Expr")) {
			return;
		}
		var rawName = staticString(params[0]);
		if (rawName == null) {
			return;
		}
		var name = rawName.toLowerCase();
		if (~/^on[a-z]+$/.match(name)) {
			requireScript(params[1], 'event-handler attribute "$rawName"', "HTML escaping does not stop script injection inside an inline handler");
		} else if (name == "src" && rawText == "script") {
			requireScriptSource(params[1], '<script> attribute "$rawName"', kind == "Static");
		} else if (URL_ATTRIBUTES.indexOf(name) != -1) {
			requireUrl(params[1], 'URL attribute "$rawName"', kind == "Static");
		} else if (name == "style") {
			requireCss(params[1], rawName);
		} else if (name == "srcdoc") {
			requireLiteralDocument(params[1], rawName);
		} else if (SRCSET_ATTRIBUTES.indexOf(name) != -1) {
			requireSrcset(params[1], rawName);
		}
	}

	/**
		A script source is code, not a link: `SafeUrl.checked` would still let a
		user pick any `https:` file, so only a literal or the script trust marker
		is accepted.
	**/
	static function requireScriptSource(value:TypedExpr, sink:String, markupLiteral:Bool = false):Void {
		if (hasTrustType(value, "TrustedScript")) {
			return;
		}
		if (staticString(value) != null) {
			// A literal keeps the literal checks of every URL sink.
			requireUrl(value, sink, markupLiteral);
			return;
		}
		Context.error('Rails HHX $sink must be a string literal or a rails.action_view.TrustedScript: the browser runs the file at that URL as script, and a scheme check such as SafeUrl.checked cannot make a user-chosen script source safe. Name the script with a literal asset path or URL, or mark a reviewed source with TrustedScript.unchecked(...).',
			value.pos);
	}

	static function requireCss(value:TypedExpr, name:String):Void {
		if (staticString(value) != null || hasTrustType(value, "SafeCss")) {
			return;
		}
		Context.error('Rails HHX attribute "$name" must be a string literal or a rails.action_view.SafeCss: HTML escaping does not stop CSS injection, so a value could add declarations or load a url(...). Build the value with SafeCss.declarations({property: value}), which filters each value, set a class or a data-* attribute instead, or mark reviewed CSS with SafeCss.unchecked(...).',
			value.pos);
	}

	static function requireLiteralDocument(value:TypedExpr, name:String):Void {
		if (staticString(value) == null) {
			Context.error('Rails HHX attribute "$name" must be a string literal: the browser parses the value as an HTML document, so an HTML-escaped value still becomes live markup and script. Write the document as a literal, or load it with src=... from a Rails route that renders a template.',
				value.pos);
		}
	}

	static function requireSrcset(value:TypedExpr, name:String):Void {
		if (hasTrustType(value, "SafeSrcset")) {
			return;
		}
		var literal = staticString(value);
		if (literal == null) {
			Context.error('Rails HHX attribute "$name" must be a string literal or a rails.action_view.SafeSrcset: the value is a list of URLs, so a String could add candidates that point anywhere. Build the list with SafeSrcset.candidates([{url: SafeUrl.checked(value), descriptor: "2x"}]), or mark a reviewed list with SafeSrcset.unchecked(...).',
				value.pos);
		}
		for (candidate in literal.split(",")) {
			var scheme = leadingScheme(normalizeUrl(candidate), SCRIPT_SCHEMES);
			if (scheme != null) {
				Context.error('Rails HHX attribute "$name" must not use the "$scheme" scheme in a candidate URL.', value.pos);
			}
		}
	}

	static function requireScript(value:TypedExpr, sink:String, reason:String):Void {
		if (staticString(value) != null || hasTrustType(value, "TrustedScript")) {
			return;
		}
		Context.error('Rails HHX $sink must be a string literal or a rails.action_view.TrustedScript: $reason. Pass data through a data-* attribute and read it from literal script, or mark reviewed script with TrustedScript.unchecked(...).',
			value.pos);
	}

	static function requireSanitizedHighlight(text:TypedExpr, sanitize:TypedExpr):Void {
		var keepsSanitizer = switch (unwrap(sanitize).expr) {
			case TConst(TNull) | TConst(TBool(true)): true;
			case _: false;
		}
		if (!keepsSanitizer && staticString(text) == null) {
			Context.error("Rails HHX <highlight> sanitize may only be turned off for a string literal text: with sanitize: false Rails prints the text as raw HTML. Keep the default sanitizer by leaving sanitize out.",
				sanitize.pos);
		}
	}

	/**
		`markupLiteral` is true for a value written as HHX attribute markup, where
		character references stay live and could spell a scheme.
	**/
	static function requireUrl(value:TypedExpr, sink:String, markupLiteral:Bool = false):Void {
		if (hasTrustType(value, "SafeUrl")) {
			return;
		}
		var literal = staticString(value);
		if (literal != null) {
			var normalized = normalizeUrl(literal);
			if (markupLiteral && ~/^[^\/?#:]*&/.match(normalized)) {
				Context.error('Rails HHX $sink must not use a character reference before the URL scheme or path: the browser decodes it, so the compiler cannot check the scheme. Write the URL as plain text.',
					value.pos);
			}
			var scheme = leadingScheme(normalized, SCRIPT_SCHEMES);
			if (scheme != null) {
				Context.error('Rails HHX $sink must not use the "$scheme" scheme: the URL would run as script. Use a literal on* handler or <javascript_tag> for inline script, or SafeUrl.unchecked(...) as the explicit escape hatch.',
					value.pos);
			}
			return;
		}
		if (!isStringLike(value.t)) {
			return;
		}
		switch (urlShape(value)) {
			case Pinned:
				return;
			case OpenOrigin(reason, pos):
				Context.error('Rails HHX $sink $reason, so the value could turn the URL into "//host/...", a protocol-relative URL to another origin (open redirect or off-site resource). Keep a literal path segment before the value, such as "/todos/" + value, pass the value to a Rails route helper (*_path/*_url), or use SafeUrl.checked(...) on the whole URL when a link to another host is intended.',
					pos);
				return;
			case Unpinned:
		}
		Context.error('Rails HHX $sink cannot take an arbitrary String expression: Rails does not check URL schemes, so a "javascript:" value would run as script. Use a Rails route helper (*_path/*_url), a string literal, a literal-prefixed path such as "/todos/" + id, SafeUrl.checked(value) for a runtime scheme allow-list, or SafeUrl.unchecked(value) as the explicit escape hatch.',
			value.pos);
	}

	/**
		Classifies a URL expression by what its shape fixes regardless of
		runtime data.

		`Pinned` needs both the scheme and the origin to be fixed: a Rails route
		helper call, a `SafeUrl`, a concatenation that starts with a literal
		scheme or path prefix, or a conditional whose branches all are.
		`OpenOrigin` is a relative literal prefix that a String value can turn
		into `//host` (see `relativePrefixHazard`). `Unpinned` is everything
		else, where the value can choose the scheme.
	**/
	static function urlShape(value:TypedExpr):UrlShape {
		if (hasTrustType(value, "SafeUrl")) {
			return Pinned;
		}
		var unwrapped = unwrap(value);
		var literal = staticString(unwrapped);
		if (literal != null) {
			return leadingScheme(normalizeUrl(literal), SCRIPT_SCHEMES) == null ? Pinned : Unpinned;
		}
		return switch (unwrapped.expr) {
			case TCall(fn, params): isRouteHelperCall(fn, params) ? Pinned : Unpinned;
			case TBinop(OpAdd, _, _):
				var parts:Array<TypedExpr> = [];
				concatParts(unwrapped, parts);
				concatShape(parts);
			case TIf(_, thenBranch, elseBranch):
				if (elseBranch == null) {
					Unpinned;
				} else {
					switch [urlShape(thenBranch), urlShape(elseBranch)] {
						case [OpenOrigin(reason, pos), _] | [_, OpenOrigin(reason, pos)]: OpenOrigin(reason, pos);
						case [Pinned, Pinned]: Pinned;
						case _: Unpinned;
					}
				}
			case TBlock(exprs) if (exprs.length == 1): urlShape(exprs[0]);
			case _: Unpinned;
		}
	}

	/** Operands of a String `+` chain, left to right. A numeric `+` stays one operand. **/
	static function concatParts(expr:TypedExpr, parts:Array<TypedExpr>):Void {
		var unwrapped = unwrap(expr);
		switch (unwrapped.expr) {
			case TBinop(OpAdd, left, right) if (isStringLike(unwrapped.t)):
				concatParts(left, parts);
				concatParts(right, parts);
			case _:
				parts.push(unwrapped);
		}
	}

	static function concatShape(parts:Array<TypedExpr>):UrlShape {
		var prefixEnd = literalRunEnd(parts, 0);
		if (prefixEnd == 0) {
			// The head is not a literal (route helper, SafeUrl, conditional). It
			// can be exactly "/" (`root_path`), so the text after it is read as
			// if it followed a literal "/".
			var head = urlShape(parts[0]);
			var joinEnd = literalRunEnd(parts, 1);
			if (!head.match(Pinned) || joinEnd == parts.length) {
				return head;
			}
			var join = StringTools.replace(normalizeUrl(literalRun(parts, 1, joinEnd)), "\\", "/");
			var opensHost = join == "" || (StringTools.startsWith(join, "/") && !~/[\/?#]/.match(join.substr(1)));
			return opensHost
				&& !printsWithoutSlash(parts[joinEnd].t) ? OpenOrigin("joins a String value to a URL that can be exactly \"/\" (for example root_path) with no literal path segment between them",
					parts[joinEnd].pos) : Pinned;
		}
		var normalized = normalizeUrl(literalRun(parts, 0, prefixEnd));
		if (prefixEnd == parts.length) {
			return leadingScheme(normalized, SCRIPT_SCHEMES) == null ? Pinned : Unpinned;
		}
		// A `/`, `?`, or `#` before any `:` makes the value a relative
		// reference; otherwise the literal must spell a complete scheme.
		if (~/^[^:]*[\/?#]/.match(normalized)) {
			var reason = relativePrefixHazard(normalized, parts[prefixEnd]);
			return reason == null ? Pinned : OpenOrigin(reason, parts[prefixEnd].pos);
		}
		return ~/^[a-z][a-z0-9+.-]*:/.match(normalized) && leadingScheme(normalized, DYNAMIC_DENIED_SCHEMES) == null ? Pinned : Unpinned;
	}

	/**
		Index after the run of compile-time strings that starts at `start`.
		Adjacent literals are read as one text, so `"/" + "/" + x` and
		`"//" + x` get the same answer whether or not Haxe folds them.
	**/
	static function literalRunEnd(parts:Array<TypedExpr>, start:Int):Int {
		var end = start;
		while (end < parts.length && staticString(parts[end]) != null) {
			end++;
		}
		return end;
	}

	static function literalRun(parts:Array<TypedExpr>, start:Int, end:Int):String {
		return [for (index in start...end) staticString(parts[index])].join("");
	}

	/**
		Why the value after the relative literal prefix `normalized` can choose
		the host, or null when it cannot.

		A URL that starts with two slashes names a host. Browsers read `\` as
		`/` there and drop tabs and newlines first, so a value such as
		`/evil.example`, `\evil.example`, or a tab followed by one of them joins a
		lone `/` prefix into `//evil.example`. A prefix that already starts with
		two slashes must end its host before the value starts.
	**/
	static function relativePrefixHazard(normalized:String, next:TypedExpr):Null<String> {
		var prefix = StringTools.replace(normalized, "\\", "/");
		if (prefix == "/") {
			return printsWithoutSlash(next.t) ? null : "joins the literal prefix \"/\" directly to a String value";
		}
		if (StringTools.startsWith(prefix, "//") && !~/[\/?#]/.match(prefix.substr(2))) {
			return "starts a host with a literal \"//\" prefix and lets a value finish it";
		}
		return null;
	}

	/** Int, Float, and Bool print as text that cannot start with `/` or `\`. **/
	static function printsWithoutSlash(type:Type):Bool {
		return switch (TypeTools.followWithAbstracts(type)) {
			case TAbstract(ref, _): ["Int", "Float", "Bool"].indexOf(ref.toString()) != -1;
			case _: false;
		}
	}

	/**
		Rails names every route helper `*_path` or `*_url`. Generated route
		externs carry that name in `@:native`; compiler-erased companion carriers
		(`@:rubyExtensionExpr`) carry it as their constant Ruby template.
	**/
	static function isRouteHelperCall(fn:TypedExpr, params:Array<TypedExpr>):Bool {
		return switch (unwrap(fn).expr) {
			case TField(_, FStatic(classRef, fieldRef)):
				var field = fieldRef.get();
				if (field.meta.has(":rubyExtensionExpr")) {
					Lambda.exists(params, param -> {
						var template = staticString(param);
						template != null
						&& ~/^[a-z_][a-z0-9_]*_(path|url)(\(|$)/.match(template);
					});
				} else {
					classRef.get().isExtern && ~/_(path|url)$/.match(nativeName(field))
					;
				}
			case _:
				false;
		}
	}

	static function nativeName(field:ClassField):String {
		for (entry in field.meta.extract(":native")) {
			if (entry.params != null && entry.params.length == 1) {
				switch (entry.params[0].expr) {
					case EConst(CString(value, _)):
						return value;
					case _:
				}
			}
		}
		return field.name;
	}

	// Browsers drop tab/newline characters inside a URL and strip leading
	// spaces and control characters before reading the scheme.
	static function normalizeUrl(value:String):String {
		var out = new StringBuf();
		for (index in 0...value.length) {
			var code = StringTools.fastCodeAt(value, index);
			if (code > 0x20) {
				out.addChar(code);
			}
		}
		return out.toString().toLowerCase();
	}

	static function leadingScheme(normalized:String, schemes:Array<String>):Null<String> {
		for (scheme in schemes) {
			if (StringTools.startsWith(normalized, scheme)) {
				return scheme;
			}
		}
		return null;
	}

	/**
		A trust abstract is recognized on the expression or on any transparent
		wrapper around it, because Haxe wraps the value in a cast when the
		abstract is passed where its underlying `String` is expected.
	**/
	static function hasTrustType(expr:TypedExpr, name:String):Bool {
		if (isTrustType(expr.t, name)) {
			return true;
		}
		return switch (expr.expr) {
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, _): hasTrustType(inner, name);
			case TBlock(exprs) if (exprs.length > 0): hasTrustType(exprs[exprs.length - 1], name);
			case _: false;
		}
	}

	static function isTrustType(type:Type, name:String):Bool {
		// `follow` resolves typedefs and inference variables and stops at
		// abstracts, so a trust abstract is never confused with its String.
		return switch (TypeTools.follow(type)) {
			case TAbstract(ref, _): ref.toString() == "rails.action_view." + name;
			case _: false;
		}
	}

	/** Strings, `Dynamic`, and unresolved types can carry an attacker-chosen scheme. **/
	static function isStringLike(type:Type):Bool {
		return switch (TypeTools.followWithAbstracts(type)) {
			case TInst(ref, _): var classType = ref.get(); (classType.pack.length == 0 && classType.name == "String") || classType.kind.match(KTypeParameter(_));
			case TDynamic(_) | TMono(_): true;
			case _: false;
		}
	}

	static function isHtmlNodeType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TEnum(ref, _): ref.toString() == "rails.action_view.HtmlNode";
			case _: false;
		}
	}

	static function ctorName(fn:TypedExpr, enumName:String):Null<String> {
		return switch (unwrap(fn).expr) {
			case TField(_, FEnum(enumRef, field)) if (enumRef.toString() == "rails.action_view." + enumName): field.name;
			case _: null;
		}
	}

	/** Compile-time string: a literal, or a static field initialized with one. **/
	static function staticString(expr:TypedExpr):Null<String> {
		return switch (unwrap(expr).expr) {
			case TConst(TString(value)): value;
			case TField(_, FStatic(_, fieldRef)):
				var init = fieldRef.get().expr();
				init == null ? null : staticString(init);
			case _: null;
		}
	}
}
#end
