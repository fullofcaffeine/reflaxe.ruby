package reflaxe.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;

/**
	Reads the text of a String constant: a literal, or a static field such as
	`TodoHooks.todoListId`, also through another constant.

	Why it is shared: an editor request does not type the value of a constant that
	has a declared type (see `EditorRequest`). Haxe keeps the source of the value in
	the `@:value` metadata of the field, and this class reads it from there.
**/
class StaticStrings {
	/** The text of `expr`, or null when Haxe does not know it at compile time. `accepts` can refuse a field. **/
	public static function of(expr:TypedExpr, ?accepts:ClassField->Bool):Null<String> {
		return switch (expr.expr) {
			case TConst(TString(value)): value;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): of(inner, accepts);
			case TField(_, FStatic(owner, _.get() => field)) if (accepts == null || accepts(field)): ofField(field, owner.get(), accepts);
			case _: null;
		}
	}

	/**
		The text of source code in a build macro, or null when it is not a constant.

		Why not `Context.typeExpr` alone: Haxe builds every waiting class before it
		types an expression in a build macro. Each view of an app did that while the
		next view was built, one call inside the other. An app with about 60 views
		then stopped with "Stack overflow". The text of a public constant with a
		literal value is in the declaration of its class, so nothing is typed for
		it. All other code is typed as before, with the same errors.
	**/
	public static function ofCode(expr:Expr, ?accepts:ClassField->Bool):Null<String> {
		return literal(expr) ?? ofPublicLiteral(expr, accepts) ?? of(Context.typeExpr(expr), accepts);
	}

	static function ofPublicLiteral(expr:Expr, accepts:Null<ClassField->Bool>):Null<String> {
		// An editor needs the typed code at its cursor.
		if (EditorRequest.active()) {
			return null;
		}
		return switch (expr.expr) {
			case EField({expr: EConst(CIdent(owner))}, name) if (~/^[A-Z]/.match(owner)):
				switch (try Context.getType(owner) catch (_:haxe.macro.Expr.Error) null) {
					case TInst(classRef, _): var field = Lambda.find(classRef.get().statics.get(),
							field -> field.name == name); // A typed use of an inline field is its value, so `accepts` does not see the field.
						field != null && field.isPublic && (accepts == null
							|| field.kind.match(FVar(AccInline, _))
							|| accepts(field)) ? sourceLiteral(field) : null;
					case _: null;
				}
			case _: null;
		}
	}

	/** The text of a String literal without interpolation, or null for other code. **/
	public static function literal(expr:Null<Expr>):Null<String> {
		return switch (expr?.expr) {
			case EConst(CString(value, quotes)) if (quotes != SingleQuotes || value.indexOf("$") < 0): value;
			case EParenthesis(inner) | ECast(inner, null): literal(inner);
			case _: null;
		}
	}

	/** The literal that Haxe keeps in the first `@:value` of an initialized field. An entry that a user wrote has a file. **/
	static function sourceLiteral(field:ClassField):Null<String> {
		var source = field.meta.extract(":value")[0];
		return source == null
			|| Context.getPosInfos(source.pos).file != "?" ? null : literal(source.params == null ? null : source.params[0]);
	}

	/** The text of the static field `field` of `owner`, or null. **/
	public static function ofField(field:ClassField, owner:ClassType, ?accepts:ClassField->Bool):Null<String> {
		// Haxe also builds every waiting class before it types the value of a field.
		var written = sourceLiteral(field);
		if (written != null) {
			return written;
		}
		var value = UserCode.body(field);
		var text = value == null ? null : of(value, accepts);
		if (text != null || !EditorRequest.active()) {
			return text;
		}
		var source = field.meta.extract(":value")[0];
		return source == null || source.params == null || source.params.length == 0 ? null : ofSource(source.params[0], owner, accepts);
	}

	/**
		A name in the source of another file can need an import of that file, which
		a macro cannot see. The text is then unknown, and the request goes on.
	**/
	static function ofSource(expr:Expr, owner:ClassType, accepts:Null<ClassField->Bool>):Null<String> {
		return switch (expr.expr) {
			case EConst(CString(_, _)): literal(expr);
			case EParenthesis(inner) | EMeta(_, inner) | ECheckType(inner, _) | ECast(inner, _): ofSource(inner, owner, accepts);
			case EConst(CIdent(name)): var own = Lambda.find(owner.statics.get(),
					field -> field.name == name); own == null || (accepts != null && !accepts(own)) ? null : ofField(own, owner, accepts);
			case EField(_, _):
				try of(Context.typeExpr(expr), accepts) catch (_:haxe.macro.Expr.Error) null;
			case _: null;
		}
	}
}
#end
