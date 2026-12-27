package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;
import reflaxe.ruby.rails.RailsTemplateUrlShape.SCRIPT_SCHEMES;
import reflaxe.ruby.rails.RailsTemplateUrlShape.UrlFinding;
import reflaxe.ruby.rails.RailsTemplateUrlShape.hasTrustType;
import reflaxe.ruby.rails.RailsTemplateUrlShape.isStringLike;
import reflaxe.ruby.rails.RailsTemplateUrlShape.normalize as normalizeUrl;
import reflaxe.ruby.rails.RailsTemplateUrlShape.startsWithAny as leadingScheme;
import reflaxe.ruby.rails.RailsTemplateUrlShape.staticString;

/**
	Fail-closed policy for HTML sinks that ERB escaping does not protect.

	`<%= value %>` HTML-escapes `value`. That is the right escaping for element
	text and for ordinary attribute values, and the wrong one in these places:

	- script text: `<script>`/`<style>` bodies, `javascript_tag` content, and
	  inline `on*` handlers. The browser reads the value as code.
	- URL sinks: `href`, `src`, `action`, `formaction`, and the URL of
	  `link_to`/`button_to`/`form_with`. Rails does not check schemes, so an
	  escaped `javascript:` value still runs when the link is followed.
	- URLs that load page content: a stylesheet link, `<base>`, `<turbo-frame>`,
	  and `<turbo-stream-source>`. The author must fix the host there, so
	  `SafeUrl.checked` is not enough. For `<iframe>`, `<frame>`, `<object>`, and
	  `<embed>` it is a warning in major 1.
	- the URL in a `<meta http-equiv="refresh">` content.
	- `to`, `from`, and `values` of an SVG animation that writes `href`: see
	  `RailsSvgAnimationPolicy`.
	- `highlight` with `sanitize: false`, which prints its text as HTML.
	- script sources: `<script src>`, SVG `<script href>`, and `javascript_include_tag`. The browser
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
	value cannot turn into `//host`; see `RailsTemplateUrlShape`), or one of the
	explicit trust abstracts in `rails.action_view`: `TrustedScript`, `SafeUrl`,
	`SafeCss`, and `SafeSrcset`. It never changes the tree and emits no Ruby.
**/
/** What the browser does with the URL of one attribute. **/
private enum UrlUse {
	/** Follows it, or shows it as an image or media file. A checked scheme is enough. **/
	Link;

	/** Loads page content from it, so the author must fix the host. `what` completes "selects ...". **/
	Content(what:String);

	/**
		Shows another document in the page. That document cannot change the page,
		and earlier releases accepted `SafeUrl.checked`, so it is a warning in major 1.
	**/
	Frame(what:String);

	/** The same as `Content`, but another attribute decides it at render time, such as `rel=${...}`. **/
	PossibleContent(what:String);

	/** Runs the file as script: see `requireScriptSource`. **/
	ScriptSource;

	/** A `<meta http-equiv="refresh">` content: a delay, then a URL. **/
	Refresh;

	/** Writes it into the `href` of an SVG element. `certain` is false when only the running app knows the attribute. **/
	Animated(certain:Bool);

	/** The same for a list of URLs with `;` between them. **/
	AnimatedList(certain:Bool);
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

	/** Turns the warnings about a host that the source leaves open into compile errors. **/
	public static inline final STRICT_ORIGINS_DEFINE = "reflaxe_ruby_strict_url_origins";

	static final STYLESHEET = "a stylesheet of the page";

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
			walk(node, null, null);
		}
		return node;
	}

	/**
		`rawText` is the enclosing `<script>`/`<style>` element name, or null
		outside one. `uses` belongs to the node whose attributes the walk visits:
		what that node does with a URL that is more than a link. The walk is generic over `TypedExpr` so nodes nested in
		conditions, loops, components, or hand-built arrays are all visited.
	**/
	static function walk(expr:TypedExpr, rawText:Null<String>, uses:Null<Map<String, UrlUse>>):Void {
		switch (expr.expr) {
			case TCall(fn, params):
				var nodeName = ctorName(fn, "HtmlNode");
				if (nodeName != null) {
					visitNode(nodeName, params, expr, rawText);
					return;
				}
				var attrName = ctorName(fn, "HtmlAttr");
				if (attrName != null) {
					visitAttr(attrName, params, uses);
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
		TypedExprTools.iter(expr, child -> walk(child, rawText, uses));
	}

	static function visitNode(name:String, params:Array<TypedExpr>, node:TypedExpr, rawText:Null<String>):Void {
		if (rawText != null && RAW_TEXT_STRUCTURE.indexOf(name) == -1) {
			rejectRawTextNode(rawText, node);
			return;
		}
		var childRawText = rawText;
		var uses = urlUses(name, params);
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
				requireUrl(params[1], "<auto_discovery_link_tag> url", Link);
			case helper if (params.length == 2 && URL_SOURCE_HELPERS.exists(helper)):
				requireUrl(params[0], "<" + URL_SOURCE_HELPERS.get(helper) + "> source", Link);
			case "LinkTo" | "ButtonTo" if (params.length == 3):
				requireUrl(params[1], "<" + helperTagName(name) + "> url", Link);
			case "LinkToBlock" | "ButtonToBlock" | "FormWith" if (params.length >= 3):
				requireUrl(params[0], "<" + helperTagName(name) + "> url", Link);
			case "FormWithModel" if (params.length >= 2):
				requireUrl(params[1], "<form_with> url", Link);
			case "Highlight" if (params.length == 4):
				requireSanitizedHighlight(params[0], params[3]);
			case _:
		}
		for (param in params) {
			walk(param, childRawText, uses);
		}
	}

	/** The URL attributes of one node that the browser uses for more than a link. **/
	static function urlUses(node:String, params:Array<TypedExpr>):Null<Map<String, UrlUse>> {
		var element = node == "Element" && params.length == 3 ? staticString(params[0]) : null;
		return switch (element == null ? node : element.toLowerCase()) {
			case "script": ["src" => ScriptSource, "href" => ScriptSource, "xlink:href" => ScriptSource];
			case "JavascriptIncludeTag": ["src" => ScriptSource];
			case "StylesheetLinkTag": ["href" => Content(STYLESHEET)];
			case "iframe" | "frame": ["src" => Frame("the page inside the frame")];
			case "object": ["data" => Frame("an embedded document")];
			case "embed": ["src" => Frame("an embedded document")];
			case "base": [
					"href" => Content("the host of every relative URL of the page, also of its scripts")
				];
			case "TurboFrame" | "turbo-frame": ["src" => Content("the HTML that Turbo puts into the page, with its scripts")];
			case "turbo-stream-source": ["src" => Content("the Turbo Stream actions that change the page")];
			case "link":
				var rel = attributeOf(params[1], "rel");
				var text = rel == null ? "" : staticString(rel);
				if (text == null) {
					["href" => PossibleContent(STYLESHEET)];
				} else {
					~/(^|\s)stylesheet(\s|$)/i.match(text) ? ["href" => Content(STYLESHEET)] : null;
				}
			case "meta": var directive = attributeOf(params[1],
					"http-equiv"); var text = directive == null ? "" : staticString(directive); text == null || StringTools.trim(text)
					.toLowerCase() == "refresh" ? ["content" => Refresh] : null;
			case "animate" | "set":
				switch (RailsSvgAnimationPolicy.target(attributeOf(params[1], "attributename"))) {
					case Url: animationUses(true);
					case PossibleUrl: animationUses(false);
					case Other: null;
				}
			case _: null;
		}
	}

	static function animationUses(certain:Bool):Map<String, UrlUse> {
		return [
			"to" => Animated(certain),
			"from" => Animated(certain),
			"values" => AnimatedList(certain)
		];
	}

	/** The value of the first attribute `name` in the attribute list of an element. The browser ignores a second one. **/
	static function attributeOf(attrs:TypedExpr, name:String):Null<TypedExpr> {
		return switch (unwrap(attrs).expr) {
			case TArrayDecl(items):
				for (item in items) {
					switch (unwrap(item).expr) {
						case TCall(fn, params) if (params.length == 2 && ctorName(fn, "HtmlAttr") != null):
							if (staticString(params[0])?.toLowerCase() == name) {
								return params[1];
							}
						case _:
					}
				}
				null;
			case _: null;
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

	static function visitAttr(kind:String, params:Array<TypedExpr>, uses:Null<Map<String, UrlUse>>):Void {
		if (params.length != 2 || (kind != "Static" && kind != "Expr")) {
			return;
		}
		var rawName = staticString(params[0]);
		if (rawName == null) {
			return;
		}
		RailsTranslationCalls.checkAttribute(rawName, params[1]);
		var name = rawName.toLowerCase();
		var use = uses?.get(name) ?? Link;
		if (~/^on[a-z]+$/.match(name)) {
			requireScript(params[1], 'event-handler attribute "$rawName"', "HTML escaping does not stop script injection inside an inline handler");
		} else if (use == ScriptSource) {
			requireScriptSource(params[1], '<script> attribute "$rawName"', kind == "Static");
		} else if (URL_ATTRIBUTES.indexOf(name) != -1) {
			requireUrl(params[1], 'URL attribute "$rawName"', use, kind == "Static");
		} else if (use == Refresh) {
			checkRefresh(params[1]);
		} else if (use.match(Animated(true)) || (use.match(Animated(false)) && staticString(params[1]) == null)) {
			requireUrl(params[1], 'SVG animation attribute "$rawName"', use, kind == "Static");
		} else if (use.match(AnimatedList(_))) {
			checkAnimatedList(params[1], rawName, use.match(AnimatedList(true)));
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
			requireUrl(value, sink, ScriptSource, markupLiteral);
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
	static function requireUrl(value:TypedExpr, sink:String, use:UrlUse, markupLiteral:Bool = false):Void {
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
		report(RailsTemplateUrlShape.isSafeUrl(value) ? RailsTemplateUrlShape.safeUrlFindings(value) : RailsTemplateUrlShape.findings(value), sink, use);
	}

	/**
		`content` of `<meta http-equiv="refresh">` is a delay and then the URL
		that the browser opens, such as `"0;url=" + url`. Earlier releases did not
		check it, so every problem is a warning in major 1.
	**/
	static function checkRefresh(value:TypedExpr):Void {
		if (staticString(value) != null || !isStringLike(value.t)) {
			return;
		}
		// The text before the first value: digits stand for a numeric delay.
		var text = "";
		var parts = RailsTemplateUrlShape.concatParts(value);
		while (parts.length > 0) {
			var literal = staticString(parts[0]);
			if (literal == null && isStringLike(parts[0].t)) {
				break;
			}
			text += literal ?? "0";
			parts.shift();
		}
		var delay = ~/^\s*[0-9.]+\s*[;,]?\s*(url\s*=\s*)?["']?/i;
		var url = delay.match(text) ? delay.matchedRight() : text;
		if (parts.length > 0) {
			report(RailsTemplateUrlShape.findingsOfParts(parts, url), '<meta http-equiv="refresh"> content', Refresh);
		}
	}

	/** `values` of an SVG animation that writes `href`, or that can write it. **/
	static function checkAnimatedList(value:TypedExpr, name:String, certain:Bool):Void {
		var sink = 'SVG animation attribute "$name"';
		switch (RailsSvgAnimationPolicy.listProblem(value)) {
			case null:
			case ScriptUrl(scheme) if (certain):
				Context.error('Rails HHX $sink must not use the "$scheme" scheme: the URL runs as script when a person clicks the link.', value.pos);
			case ScriptUrl(_):
			case OpenList:
				var advice = 'Write the list as a literal, use one <set attributeName="href" to=$${SafeUrl.checked(value)} begin="..." /> for each URL, or mark a reviewed list with SafeUrl.unchecked(value).';
				if (certain) {
					Context.error('Rails HHX $sink is a list of URLs for "href", so it cannot take a String expression: a value with ";" adds a URL, and a "javascript:" URL runs as script when a person clicks the link. $advice',
						value.pos);
				}
				warn('$sink takes a String, and attributeName is not known at compile time. If it is "href", the value can add a "javascript:" URL, which runs as script when a person clicks the link. Write attributeName as a literal. $advice',
					value.pos);
		}
	}

	/** Reports what a URL leaves open, the errors first. **/
	static function report(findings:Array<UrlFinding>, sink:String, use:UrlUse):Void {
		var content = switch (use) {
			case Content(what) | Frame(what) | PossibleContent(what): what;
			case _: null;
		}
		var reviewed = content == null ? "or use SafeUrl.checked(...) on the whole URL when a link to another host is intended" : "or mark a URL that you reviewed with SafeUrl.unchecked(...)";
		var warnings:Array<{text:String, pos:Position}> = [];
		for (finding in findings) {
			switch (finding) {
				case OpenScheme(pos) if (use == Refresh):
					warnings.push({
						text: '$sink takes the page to open from a String, so the value can send the reader to any site. Write the target in the source, such as "0;url=" + Routes.todosPath(), or use "0;url=" + SafeUrl.checked(value) when another host is intended.',
						pos: pos
					});
				case OpenScheme(pos) if (use.match(Animated(false))):
					warnings.push({
						text: '$sink takes a String, and attributeName is not known at compile time. If it is "href", the value can be a "javascript:" URL, which runs as script when a person clicks the link. Write attributeName as a literal, or use SafeUrl.checked(value) when the value is a URL.',
						pos: pos
					});
				case OpenScheme(pos):
					var checked = content == null ? "SafeUrl.checked(value) for a runtime scheme allow-list, " : "";
					Context.error('Rails HHX $sink cannot take an arbitrary String expression: Rails does not check URL schemes, so a "javascript:" value would run as script. Use a Rails route helper (*_path/*_url), a string literal, a literal-prefixed path such as "/todos/" + id, ${checked}or SafeUrl.unchecked(value) as the explicit escape hatch.',
						pos);
				case OpenOrigin(reason, unknownPath, pos):
					var text = '$sink $reason, so the value could turn the URL into "//host/...", a protocol-relative URL to another origin (open redirect or off-site resource). Keep a literal path segment before the value, such as "/todos/" + value, pass the value to a Rails route helper (*_path/*_url), $reviewed.'
						+
						(unknownPath ? " If the helper is in a generated Routes.hx, run `bundle exec rake hxruby:gen:routes`: it records the path of each route, and the compiler then accepts a helper whose path is not \"/\"." : "");
					// Earlier releases did not check these sinks, and no script can run.
					if (use == Refresh || use.match(Animated(_))) {
						warnings.push({text: text, pos: pos});
					} else {
						Context.error("Rails HHX " + text, pos);
					}
				case OpenHost(pos):
					warnings.push({
						text: '$sink joins a String value to a literal that does not end its host, so a value such as ".evil.example" or "@evil.example" changes the host. End the host with "/" before the value, such as "https://example.com/" + value, $reviewed.',
						pos: pos
					});
				case OpenWord(pos):
					warnings.push({
						text: '$sink starts with a literal word in a conditional and then a String value, so a value with ":" could turn the word into a URL scheme. Start the URL with "/", or with "./" to keep it relative to the page.',
						pos: pos
					});
				case DoubleSlash(pos):
					warnings.push({
						text: '$sink joins a route helper that returns "/" to a literal that starts with "/". The URL then starts with "//", and the browser reads the next part as a host. Remove the first "/" of the literal, such as Routes.rootPath() + "notes/".',
						pos: pos
					});
				case OpenGlob(pos):
					warnings.push({
						text: '$sink gives a String value to a route whose path starts with a glob, such as "/*page". Rails does not escape a glob, so the value "/evil.example" gives "//evil.example" and the browser reads it as a host. Join the value to a literal, such as Routes.pagePath("docs/" + value), or give the route a first segment, such as "/pages/*page", $reviewed.',
						pos: pos
					});
				case AnyHost(true, pos) if (use.match(Content(_))):
					Context.error('Rails HHX $sink selects $content. SafeUrl.checked(...) accepts every host, so a user could select it. Write the host in the source: a string literal, a Rails route helper (*_path/*_url), or a literal prefix such as "/themes/" + value. For a URL that you reviewed, write SafeUrl.unchecked(SafeUrl.checked(value)).',
						pos);
				case AnyHost(checked, pos) if (content != null):
					var reason = checked ? "SafeUrl.checked(...) accepts every host, so a user could select it" : "the compiler cannot see which hosts this SafeUrl allows";
					warnings.push({
						text: '$sink can select $content: $reason. Write the host in the source: a string literal, a Rails route helper (*_path/*_url), or a literal prefix such as "/themes/" + value. For a URL that you reviewed, write ${checked ? "SafeUrl.unchecked(SafeUrl.checked(value))" : "SafeUrl.unchecked(value)"}.',
						pos: pos
					});
				case AnyHost(_, _):
			}
		}
		for (warning in warnings) {
			warn(warning.text, warning.pos);
		}
	}

	/** `RHX2041`: a warning in major 1, and an error with the strict define. **/
	static function warn(text:String, pos:Position):Void {
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.URL_HOST_OPEN) + "Rails HHX " + text;
		if (Context.defined(STRICT_ORIGINS_DEFINE)) {
			Context.error(message, pos);
		} else {
			Context.warning(message
				+ " This becomes a compile error in the next major release; define "
				+ STRICT_ORIGINS_DEFINE
				+ " to make it an error now.", pos);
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
}
#end
