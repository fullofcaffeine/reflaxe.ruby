package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;

/**
	Tells whether a view value can be null, for the default value of a
	view-local helper (`RailsViewHelperInlining.withDefaults`).

	The answer is false only when Haxe proves it: a literal, the result of an
	operator or of a String function, or a plain Int, Float, or Bool type. An
	array element is not proved, because Haxe gives null outside the array.
**/
class RailsViewNullability {
	public static function canBeNull(value:TypedExpr):Bool {
		return switch (value.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _) | TBinop(OpAssign, _, inner): canBeNull(inner);
			case TConst(constant): constant == TNull;
			case TBinop(_, _, _) | TUnop(_, _, _) | TArrayDecl(_) | TObjectDecl(_) | TNew(_, _, _) | TFunction(_): false;
			case TArray(_, _): true;
			case TIf(_, whenTrue, whenFalse): whenFalse == null || canBeNull(whenTrue) || canBeNull(whenFalse);
			case TCall({expr: TField(_, access)}, _) if (givesText(access)): false;
			case _: isNullable(value.t);
		}
	}

	/** True for a local, or a field of one, such as `locals.count`: reading it twice gives one value. **/
	public static function isVariableRead(value:TypedExpr):Bool {
		return switch (unwrapTypedExpr(value).expr) {
			case TLocal(_): true;
			case TField(target, FAnon(_.get() => {kind: FVar(_, _)})): isVariableRead(target);
			case _: false;
		}
	}

	/** True for the std functions that always return a String. **/
	static function givesText(access:FieldAccess):Bool {
		return switch (access) {
			case FInstance(_.toString() => "String", _, _): true;
			case FInstance(_.toString() => "Array", _, _.get().name => "join"): true;
			case FStatic(_.toString() => "StringTools", _): true;
			case FStatic(_.toString() => "Std", _.get().name => "string"): true;
			case _: false;
		}
	}

	static function isNullable(type:Type):Bool {
		return switch (type) {
			case TAbstract(_.toString() => "Int" | "Float" | "Bool" | "UInt" | "Single", _): false;
			case TAbstract(_.toString() => "Null", _): true;
			case TAbstract(_.get() => found, params): found.meta.has(":coreType") || isNullable(haxe.macro.TypeTools.applyTypeParameters(found.type,
					found.params, params));
			case TType(_.get() => found, params): isNullable(haxe.macro.TypeTools.applyTypeParameters(found.type, found.params, params));
			case TLazy(load): isNullable(load());
			case TMono(_.get() => found) if (found != null): isNullable(found);
			case _: true;
		}
	}
}
#end
