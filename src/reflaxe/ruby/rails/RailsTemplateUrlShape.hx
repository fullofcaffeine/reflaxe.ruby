package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import reflaxe.ruby.compiler.RubyMetadataLiterals.metadataStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;

/** One thing that the source text of a URL does not fix. **/
enum UrlFinding {
	/** The value can choose the scheme, also `javascript:`. **/
	OpenScheme(pos:Position);

	/**
		A relative prefix that the value can turn into `//host`. `reason`
		completes "The sink ...". `unknownPath` is true when a recorded route
		path could prove the URL safe.
	**/
	OpenOrigin(reason:String, unknownPath:Bool, pos:Position);

	/** An absolute prefix whose host the value can continue, such as `"https://example.com" + value`. **/
	OpenHost(pos:Position);

	/** A conditional that starts the URL with a word, such as `"todo-"`: a value with `:` can make it a scheme. **/
	OpenWord(pos:Position);

	/** A `SafeUrl`, which can name any host. `checked` is true when the source shows `SafeUrl.checked(...)`. **/
	AnyHost(checked:Bool, pos:Position);

	/** A route helper whose path starts with a glob, such as `/*page`, and a String value for the glob. **/
	OpenGlob(pos:Position);

	/** A route helper that returns `/`, joined to a literal that starts with `/`. The literal becomes the host. **/
	DoubleSlash(pos:Position);
}

/** Where the text that `RailsTemplateUrlShape.read` has read so far starts. **/
private enum UrlHead {
	/** In the source: a literal, or the recorded path of a route helper. **/
	Known;

	/**
		In the source, in one branch of a conditional. `size` operands of the
		branch are still to read; `end` is the length of the text at its end.
	**/
	Branch(size:Int, end:Int);

	/** With the `/` of a route helper that returns exactly `/`. **/
	RootRoute;

	/** With a `/` that stands for a route helper or a `SafeUrl` of unknown text. `/` is the worst case. **/
	Unknown(isHelper:Bool);
}

/**
	Reads what a URL expression in a view fixes, whatever the runtime values are.

	`findings` returns an empty list when the source fixes the scheme and the
	host. It knows nothing about the attribute: `RailsTemplateSinkPolicy` decides
	which findings are an error, a warning, or no problem there.

	A concatenation is read from left to right as the text that the browser gets.
	Literals add their text, a number adds a digit, and a conditional is read
	once for each branch. The first String that is not known at compile time ends
	the reading: the text before it must already end the host.

	A route helper adds the start of its path when `Routes.hx` records it in
	`@:railsRoutePath`. The Rails route table is the only place that knows this
	path, so without the metadata the compiler assumes that it can be `/`.
**/
class RailsTemplateUrlShape {
	public static final SCRIPT_SCHEMES = ["javascript:", "vbscript:"];
	static final DYNAMIC_DENIED_SCHEMES = ["javascript:", "vbscript:", "data:"];

	// A scheme whose URL has a host. Browsers skip any number of slashes before it.
	static final HOST_SCHEME = ~/^(https?|wss?|ftp):\/*/;

	// Each conditional reads the rest of the URL twice, so the number of
	// conditionals in one URL has a limit. Real URLs use one or two.
	static inline final MAX_BRANCHES = 64;

	var branches = 0;
	final found:Array<UrlFinding> = [];

	function new() {}

	/** What `value` leaves open. `prefix` is text that the browser reads before the value. **/
	public static function findings(value:TypedExpr, prefix:String = ""):Array<UrlFinding> {
		return findingsOfParts(concatParts(value), prefix);
	}

	/** The same for the operands of a concatenation; see `concatParts`. **/
	public static function findingsOfParts(parts:Array<TypedExpr>, prefix:String = ""):Array<UrlFinding> {
		var shape = new RailsTemplateUrlShape();
		shape.read(parts, normalize(prefix), Known, false);
		return shape.found;
	}

	/** Operands of a String `+` chain, left to right. A numeric `+` stays one operand. **/
	public static function concatParts(expr:TypedExpr):Array<TypedExpr> {
		var unwrapped = unwrap(expr);
		return switch (unwrapped.expr) {
			case TBinop(OpAdd, left, right) if (isStringLike(unwrapped.t)): concatParts(left).concat(concatParts(right));
			case TBlock([single]) if (!isSafeUrl(expr)): concatParts(single);
			// Not unwrapped: the cast around a SafeUrl holds its type.
			case _: [expr];
		}
	}

	/**
		Reads `parts` after `text`. `head` says where `text` starts, and
		`hasNumber` is true when a number is part of `text`.
	**/
	function read(parts:Array<TypedExpr>, text:String, head:UrlHead, hasNumber:Bool):Void {
		var size = 0;
		var end = 0;
		switch (head) {
			case Branch(left, length):
				size = left;
				end = length;
			case _:
		}
		for (index in 0...parts.length) {
			if (size > 0 && index == size) {
				end = text.length;
			}
			var part = parts[index];
			var literal = staticString(part);
			if (literal != null) {
				text += normalize(literal);
				continue;
			}
			if (text != "" && printsNumber(part.t)) {
				text += "0";
				hasNumber = true;
				continue;
			}
			var open = openBefore(text, index < size ? Known : head, end, hasNumber, part.pos);
			if (open == null) {
				atEnd(text, head, false, part.pos);
				return;
			}
			var rest = parts.slice(index + 1);
			switch (unwrap(part).expr) {
				case TIf(_, whenTrue, whenFalse) if (whenFalse != null && !isSafeUrl(part) && branches < MAX_BRANCHES):
					branches++;
					for (branch in [concatParts(whenTrue), concatParts(whenFalse)]) {
						var inner = switch (head) {
							case _ if (text == ""): Branch(branch.length, 0);
							case Branch(_, _) if (index < size): Branch(size - index - 1 + branch.length, 0);
							case Branch(_, _): Branch(0, end);
							case _: head;
						}
						read(branch.concat(rest), text, inner, hasNumber);
					}
				case _ if (text == ""):
					readHead(part, rest);
				case _ if ((open.match(OpenWord(_)) || namesHost(text)) && isPathHelper(part)):
					// "https://example.com" + todosPath(): the path starts with "/".
				case _:
					add(open);
			}
			return;
		}
		if (parts.length > 0) {
			atEnd(text, head, hasNumber, parts[0].pos);
		}
	}

	/** Reads a URL that starts with `head`, which is no literal, no number, and no conditional. **/
	function readHead(head:TypedExpr, rest:Array<TypedExpr>):Void {
		if (isSafeUrl(head)) {
			for (finding in safeUrlFindings(head)) {
				add(finding);
			}
			read(rest, "/", Unknown(false), false);
			return;
		}
		var helper = routeHelper(head);
		if (helper == null) {
			add(OpenScheme(head.pos));
			return;
		}
		var path = helper.path;
		if (path != null && StringTools.endsWith(helper.name, "_url")) {
			// Rails always writes a path after the host, at least "/".
			read(rest, "https://route.example/", Known, false);
		} else if (path != null && RailsRoutePattern.hasKnownStart(path)) {
			// One letter stands for the first segment of the path.
			read(rest, "/a", Known, false);
		} else {
			if (path != null
				&& RailsRoutePattern.startsWithGlob(path)
				&& helper.params.length > 0
				&& canStartWithSlash(helper.params[0])) {
				add(OpenGlob(head.pos));
			}
			var isRoot = path == "/" || (path == null && helper.name == "root_path");
			read(rest, "/", isRoot ? RootRoute : Unknown(path == null), false);
		}
	}

	/**
		What a String after `text` can change, or null when `text` fixes the
		scheme and the host.

		Earlier releases did not read the text of a conditional or of a helper
		together with the text after it. A form that only this reading finds is a
		warning. `branchEnd` and `hasNumber` tell these forms from the old errors.
	**/
	static function openBefore(text:String, head:UrlHead, branchEnd:Int, hasNumber:Bool, pos:Position):Null<UrlFinding> {
		if (text == "") {
			return OpenScheme(pos);
		}
		var prefix = slashes(text);
		// A `/`, `?`, or `#` before any `:` makes the value a relative
		// reference; otherwise the literal must spell a complete scheme.
		if (~/^[^:]*[\/?#]/.match(prefix)) {
			if (prefix != "/" && (!StringTools.startsWith(prefix, "//") || ~/^\/+[^\/?#]+[\/?#]/.match(prefix))) {
				return null;
			}
			var afterBranch = prefix.substr(branchEnd);
			return switch (head) {
				case Branch(_, _) if (afterBranch != "" && !StringTools.startsWith(afterBranch, "/")): OpenHost(pos);
				// Browsers skip the extra slashes.
				case Known | RootRoute | Unknown(_) if (StringTools.startsWith(prefix, "///")): OpenHost(pos);
				// Earlier releases accepted a number before the value. `atEnd` reports the second slash of a root helper.
				case RootRoute | Unknown(_) if (hasNumber): null;
				case Known | Branch(_, _) if (prefix == "/"): OpenOrigin("joins the literal prefix \"/\" directly to a String value", false, pos);
				case Known | Branch(_, _): OpenOrigin("starts a host with a literal \"//\" prefix and lets a value finish it", false, pos);
				case _: OpenOrigin("joins a String value to a URL that can be exactly \"/\" (for example root_path) with no literal path segment between them",
						head.match(Unknown(true)), pos);
			}
		}
		if (startsWithAny(prefix, DYNAMIC_DENIED_SCHEMES) != null) {
			return OpenScheme(pos);
		}
		if (!~/^[a-z][a-z0-9+.-]*:/.match(prefix)) {
			// Earlier releases accepted a value after `(cond ? "a" : "b") + "-"`.
			return head.match(Branch(_, _)) && prefix.length > branchEnd ? OpenWord(pos) : OpenScheme(pos);
		}
		return HOST_SCHEME.match(prefix) && !~/[\/?#]/.match(HOST_SCHEME.matchedRight()) ? OpenHost(pos) : null;
	}

	/** The checks of a text that no value can change any more. **/
	function atEnd(text:String, head:UrlHead, hasNumber:Bool, pos:Position):Void {
		if (startsWithAny(text, hasNumber ? DYNAMIC_DENIED_SCHEMES : SCRIPT_SCHEMES) != null) {
			add(OpenScheme(pos));
		} else if (head == RootRoute && StringTools.startsWith(slashes(text), "//")) {
			add(DoubleSlash(pos));
		}
	}

	/** True when `text` has started a host, so a following `/` ends that host. **/
	static function namesHost(text:String):Bool {
		var prefix = slashes(text);
		return HOST_SCHEME.match(prefix) ? HOST_SCHEME.matchedRight() != "" : ~/^\/\/+[^\/]/.match(prefix);
	}

	/** The two branches of one conditional can report the same place. **/
	function add(finding:UrlFinding):Void {
		if (!Lambda.exists(found, known -> known.getName() == finding.getName() && positionOf(known) == positionOf(finding))) {
			found.push(finding);
		}
	}

	static function positionOf(finding:UrlFinding):String {
		return Std.string(switch (finding) {
			case OpenScheme(pos) | OpenOrigin(_, _, pos) | OpenHost(pos) | OpenWord(pos) | AnyHost(_, pos) | OpenGlob(pos) | DoubleSlash(pos): pos;
		});
	}

	/**
		The hosts that a `SafeUrl` expression leaves open. `SafeUrl.unchecked` is
		the reviewed form, so it leaves none, and neither does `SafeUrl.checked`
		of a URL whose own text fixes the host.
	**/
	public static function safeUrlFindings(expr:TypedExpr):Array<UrlFinding> {
		var unwrapped = unwrap(expr);
		return switch (unwrapped.expr) {
			case TIf(_, whenTrue, whenFalse) if (whenFalse != null): safeOrPlain(whenTrue).concat(safeOrPlain(whenFalse));
			case TBlock(exprs) if (exprs.length > 0): safeOrPlain(exprs[exprs.length - 1]);
			case TCall({expr: TField(_, FStatic(_.toString() => "rails.action_view.TrustedValueFragments", _.get().name => name))}, [value]):
				name == "url"
				|| safeOrPlain(value).length == 0 ? [] : [AnyHost(name == "allowListedUrl", unwrapped.pos)];
			case _: [AnyHost(false, unwrapped.pos)];
		}
	}

	static function safeOrPlain(expr:TypedExpr):Array<UrlFinding> {
		return isSafeUrl(expr) ? safeUrlFindings(expr) : findings(expr);
	}

	/**
		Rails names every route helper `*_path` or `*_url`. Generated route
		externs carry that name in `@:native`; compiler-erased companion carriers
		(`@:rubyExtensionExpr`) carry it as their constant Ruby template.
		`path` is the recorded path pattern, or null when the source has none.
	**/
	static function routeHelper(expr:TypedExpr):Null<{name:String, path:Null<String>, params:Array<TypedExpr>}> {
		var arguments:Array<TypedExpr> = [];
		var field = switch (unwrap(expr).expr) {
			case TCall(fn, params):
				arguments = params;
				switch (unwrap(fn).expr) {
					case TField(_, FStatic(classRef, fieldRef)):
						var found = fieldRef.get();
						if (found.meta.has(":rubyExtensionExpr")) {
							for (param in params) {
								var template = staticString(param);
								var name = ~/^([a-z_][a-z0-9_]*_(path|url))(\(|$)/;
								if (template != null && name.match(template)) {
									return {name: name.matched(1), path: null, params: params};
								}
							}
							null;
						} else {
							classRef.get().isExtern ? found : null;
						}
					case _: null;
				}
			case _: null;
		}
		if (field == null) {
			return null;
		}
		var name = metadataText(field, ":native") ?? field.name;
		return ~/_(path|url)$/.match(name) ? {name: name, path: RailsRoutePattern.recorded(field), params: arguments} : null;
	}

	/** True for a String value whose first character the source does not fix. **/
	static function canStartWithSlash(value:TypedExpr):Bool {
		var first = concatParts(value)[0];
		// `RouteParam` converts its value through inline functions, which leave a block around it.
		var carried = reflaxe.ruby.compiler.RubyIdentityCarrier.value(first);
		if (carried != null) {
			return canStartWithSlash(carried);
		}
		switch (unwrap(first).expr) {
			case TIf(_, whenTrue, whenFalse) if (whenFalse != null):
				return canStartWithSlash(whenTrue) || canStartWithSlash(whenFalse);
			case _:
		}
		var literal = staticString(first);
		// An empty literal fixes nothing: the next part can start the value.
		return literal == null || literal == "" ? isStringLike(unwrap(first).t) : ~/^[\/\\]/.match(literal);
	}

	static function isPathHelper(expr:TypedExpr):Bool {
		var helper = routeHelper(expr);
		return helper != null && StringTools.endsWith(helper.name, "_path");
	}

	static function metadataText(field:ClassField, name:String):Null<String> {
		for (entry in field.meta.extract(name)) {
			if (entry.params != null && entry.params.length == 1) {
				return metadataStringLiteral(entry.params[0]);
			}
		}
		return null;
	}

	/** Browsers read `\` as `/` in the part of a URL that names the host. **/
	static function slashes(text:String):String {
		return StringTools.replace(text, "\\", "/");
	}

	// Browsers drop tab/newline characters inside a URL and strip leading
	// spaces and control characters before reading the scheme.
	public static function normalize(value:String):String {
		var out = new StringBuf();
		for (index in 0...value.length) {
			var code = StringTools.fastCodeAt(value, index);
			if (code > 0x20) {
				out.addChar(code);
			}
		}
		return out.toString().toLowerCase();
	}

	/** The scheme of `schemes` that the normalized text starts with, or null. **/
	public static function startsWithAny(normalized:String, schemes:Array<String>):Null<String> {
		for (scheme in schemes) {
			if (StringTools.startsWith(normalized, scheme)) {
				return scheme;
			}
		}
		return null;
	}

	/** Int, Float, and Bool print as text with no `/`, `\`, `@`, or `:`. **/
	static function printsNumber(type:Type):Bool {
		return switch (TypeTools.followWithAbstracts(type)) {
			case TAbstract(ref, _): ["Int", "Float", "Bool"].indexOf(ref.toString()) != -1;
			case _: false;
		}
	}

	/** Strings, `Dynamic`, and unresolved types can carry an attacker-chosen scheme. **/
	public static function isStringLike(type:Type):Bool {
		return switch (TypeTools.followWithAbstracts(type)) {
			case TInst(ref, _): var classType = ref.get(); (classType.pack.length == 0 && classType.name == "String") || classType.kind.match(KTypeParameter(_));
			case TDynamic(_) | TMono(_): true;
			case _: false;
		}
	}

	public static function isSafeUrl(expr:TypedExpr):Bool {
		return hasTrustType(expr, "SafeUrl");
	}

	/** True when the source shows `SafeUrl.unchecked(...)`. **/
	public static function isUncheckedUrl(expr:TypedExpr):Bool {
		return switch (unwrap(expr).expr) {
			case TCall({expr: TField(_, FStatic(_.toString() => "rails.action_view.TrustedValueFragments", _.get().name => "url"))}, _): true;
			case _: false;
		}
	}

	/**
		A trust abstract is recognized on the expression or on any transparent
		wrapper around it, because Haxe wraps the value in a cast when the
		abstract is passed where its underlying `String` is expected.
	**/
	public static function hasTrustType(expr:TypedExpr, name:String):Bool {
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

	/** Compile-time string: a literal, or a static field initialized with one. **/
	public static function staticString(expr:TypedExpr):Null<String> {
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
