package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.ast.RubyAST;
import reflaxe.ruby.compiler.RubyMetadataLiterals.metadataStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;

/**
	Reads the path pattern of a Rails route, such as `(/:locale)/notes/:id`.
	`hxruby:gen:routes` records it on each route helper as `@:railsRoutePath`.
	A segment in parentheses is optional, and it is no parameter of the Haxe
	function.
**/
class RailsRoutePattern {
	static inline final META = ":railsRoutePath";

	/** The recorded path pattern of a route helper, or null. **/
	public static function recorded(field:ClassField):Null<String> {
		// This runs for each static call: look for the metadata before reading it.
		if (!field.meta.has(META)) {
			return null;
		}
		for (entry in field.meta.extract(META)) {
			if (entry.params != null && entry.params.length == 1) {
				return metadataStringLiteral(entry.params[0]);
			}
		}
		return null;
	}

	/** `path` without its optional segments: what the helper returns when no optional value is known. **/
	public static function required(path:String):String {
		var depth = 0;
		var out = new StringBuf();
		for (index in 0...path.length) {
			switch (path.charAt(index)) {
				case "(":
					depth++;
				case ")":
					depth--;
				case char if (depth == 0):
					out.add(char);
				case _:
			}
		}
		return out.toString();
	}

	/**
		True when the source fixes the first segment of the path, so the helper
		returns neither `/` nor a URL that starts with `//`. Rails writes the
		optional segments before it as `/value`, and escapes a `/` in the value.
		It does not escape a glob.
	**/
	public static function hasKnownStart(path:String):Bool {
		return ~/^(\(\/[^()*]+\))*\/[^\/:*(]/.match(path);
	}

	/** True when the path can start with the value of a glob, as in `/*page`. Rails writes that value as it is, so `/evil` gives `//evil`. **/
	public static function startsWithGlob(path:String):Bool {
		return ~/^(\(\/[^()*]+\))*\/\*/.match(path);
	}

	/**
		The Ruby names of the arguments of `field`, or null when the call passes
		them by position.

		Rails gives a positional argument to the first segment of the path, also
		when that segment is optional: with a constraint on `:locale`,
		`note_path(5)` for `(/:locale)/notes/:id` sets the locale to 5 and raises.
		`note_path(id: 5)` is right for every route. The generator did not write
		helpers for these paths in earlier releases, so all older calls keep
		their form.
	**/
	public static function argumentNames(field:ClassField, count:Int):Null<Array<String>> {
		var path = recorded(field);
		if (count == 0 || path == null || !StringTools.startsWith(path, "(")) {
			return null;
		}
		var names = segments(required(path));
		return names.length == count ? names : null;
	}

	/** The names of the `:name` and `*name` segments of `path`, also of the optional ones. **/
	public static function segments(path:String):Array<String> {
		var names = [];
		var rest = path;
		var segment = ~/[:*]([A-Za-z_][A-Za-z0-9_]*)/;
		while (segment.match(rest)) {
			names.push(segment.matched(1));
			rest = segment.matchedRight();
		}
		return names;
	}

	/** The call of a route helper that passes its arguments by name, or null for every other call. **/
	public static function call(callee:TypedExpr, params:Array<TypedExpr>, compile:TypedExpr->RubyExpr):Null<RubyExpr> {
		return switch (unwrap(callee).expr) {
			case TField(_, FStatic(_, _.get() => field)) if (params.length > 0):
				var names = argumentNames(field, params.length);
				var helper = names == null ? null : nativeName(field);
				helper == null ? null : RubyCallableCall(RubyLocal("self"), helper, [
					for (index in 0...params.length)
						RubyKeywordArgument(names[index], compile(params[index]))
				]);
			case _: null;
		}
	}

	/** The printed arguments of a static call in a template. **/
	public static function templateArguments(field:ClassField, args:Array<String>):String {
		var names = argumentNames(field, args.length);
		return (names == null ? args : [for (index in 0...args.length) names[index] + ": " + args[index]]).join(", ");
	}

	static function nativeName(field:ClassField):Null<String> {
		for (entry in field.meta.extract(":native")) {
			if (entry.params != null && entry.params.length == 1) {
				return metadataStringLiteral(entry.params[0]);
			}
		}
		return null;
	}
}
#end
