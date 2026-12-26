package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.TypedExpr;

/**
	Pure readers of typed-AST literals, metadata literals, and type names.

	The compiler root and the Rails services all ask the same small questions:
	which literal is under the typer's wrappers, is this metadata present, what
	is the full name of this type, which static function does this call name,
	and which field does this access reach. Each service used to keep a private
	copy of the answer. This module is the one copy.

	Every function is pure: it reads its arguments, reports no error, and keeps
	no state. The module has no dependency on `RubyCompiler` and lowers no
	expression, so any compiler or Rails service can import it. Callers import
	the functions by name (`import reflaxe.ruby.compiler.RubyMetadataLiterals.hasMeta;`)
	so that call sites stay unqualified.
**/
class RubyMetadataLiterals {
	/** Removes the casts, parentheses, and metadata that the typer wraps around an expression. **/
	public static function unwrapTypedExpr(expr:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TCast(inner, _) | TParenthesis(inner) | TMeta(_, inner): unwrapTypedExpr(inner);
			case _: expr;
		}
	}

	/** The value of a String literal, or null. An empty literal returns the empty String. **/
	public static function typedStringLiteral(expr:TypedExpr):Null<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): value;
			case _: null;
		}
	}

	/** The value of a non-empty String literal in metadata, or null. **/
	public static function metadataStringLiteral(expr:haxe.macro.Expr):Null<String> {
		return switch (expr.expr) {
			case EConst(CString(value, _)) if (value.length > 0): value;
			case _: null;
		}
	}

	/** True when `meta` carries the metadata `name`, for example `":railsModel"`. **/
	public static function hasMeta(meta:Null<haxe.macro.Type.MetaAccess>, name:String):Bool {
		return meta != null && meta.has != null && meta.has(name);
	}

	/** The first String parameter of the metadata `name`, or null. Short for `metaStringParam(meta, name, 0)`. **/
	public static function metaStringValue(meta:Null<haxe.macro.Type.MetaAccess>, name:String):Null<String> {
		return metaStringParam(meta, name, 0);
	}

	/**
		The non-empty String literal at parameter `index` of the first `name`
		metadata entry. Returns null when the entry or the parameter is missing,
		or when the parameter is not a non-empty String literal.
	**/
	public static function metaStringParam(meta:Null<haxe.macro.Type.MetaAccess>, name:String, index:Int):Null<String> {
		if (meta == null || meta.extract == null) {
			return null;
		}
		var entries = meta.extract(name);
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length <= index) {
			return null;
		}
		return switch (entries[0].params[index].expr) {
			case EConst(CString(value, _)) if (value.length > 0): value;
			case _: null;
		}
	}

	/** The dotted Haxe name of a type from its package and name. **/
	public static function fullTypeName(pack:Array<String>, name:String):String {
		if (pack == null || pack.length == 0) {
			return name;
		}
		return pack.concat([name]).join(".");
	}

	/**
		Whether `owner`, a name of `staticCallInfo`, is the abstract `path` or the
		class that Haxe makes for its functions: `rails.active_record._Sql.Sql_Impl_`
		for `rails.active_record.Sql`. An app can have its own abstract `Sql`, so
		the package counts and not only the name.
	**/
	public static function isAbstract(owner:String, path:String):Bool {
		var dot = path.lastIndexOf(".") + 1;
		return owner == path
			|| (StringTools.startsWith(owner, path.substr(0, dot)) && StringTools.endsWith(owner, "." + path.substr(dot) + "_Impl_"));
	}

	/** The owner type and field name of a static-function callee, or null for any other callee. **/
	public static function staticCallInfo(callee:TypedExpr):Null<{owner:String, name:String}> {
		return switch (callee.expr) {
			case TField(_, FStatic(classRef, fieldRef)):
				var classType = RubyTypeSnapshots.classOf(classRef);
				{owner: fullTypeName(classType.pack, classType.name), name: fieldRef.toString()};
			case _:
				null;
		}
	}

	/** The Haxe name of the field that `access` reaches. **/
	public static function fieldAccessRawName(access:haxe.macro.Type.FieldAccess):String {
		// `Ref<ClassField>.toString()` is the field name; `get().name` would first encode the
		// whole field for the macro interpreter, and this runs for most call/field lowerings.
		return switch (access) {
			case FInstance(_, _, field) | FStatic(_, field): field.toString();
			case FAnon(fieldRef) | FClosure(_, fieldRef): fieldRef.toString();
			case FDynamic(name): name;
			case FEnum(_, field): field.name;
		}
	}
}
#end
