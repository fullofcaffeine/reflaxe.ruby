package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;

/**
	Decides whether an operand can hold any value at run time, so an operator
	such as `+` must use Haxe's Dynamic rules and not a Ruby operator chosen
	from the static type.

	The static type answers this for a `Dynamic` operand. It does not answer it
	for a local that receives a Dynamic value. In

	```haxe
	var o = haxe.Json.parse(text);
	Sys.println(o.d + o.e);
	```

	the typer gives `o` a fresh monomorph, not `Dynamic`, and later binds it to
	the structure `{d:Int, e:Int}` because `+` on two unknown types defaults to
	`Int`. The value is still whatever the parser returned, and no check runs at
	the assignment. Reads rooted in such a local are therefore treated as
	Dynamic: `o.d + o.e` concatenates when `d` holds a String, as it does on the
	interpreter.

	The typed AST does not record whether a local has a type annotation: bound
	monomorphs are gone when the compiler receives it, so `var o:{d:Int} = ...`
	and the inferred form are the same node. The rule therefore covers every
	local that is initialized from a Dynamic value. A value that reaches a typed
	place in any other way (a parameter, a class field, the result of a call, a
	later assignment) keeps its static type.
**/
class RubyDynamicValueSemantics {
	/** Locals initialized from a Dynamic value without a Dynamic type of their own, by variable id. **/
	static var dynamicBackedLocals:Map<Int, Bool> = [];

	/** Clears request-local facts; variable ids are only unique in one compilation. **/
	public static function reset():Void {
		dynamicBackedLocals = [];
	}

	/**
		Records the local declared by `statement` when its initial value is
		Dynamic and its own type is not.

		Call this before lowering the statement. Haxe declares a local before its
		uses, so every later read sees the fact.
	**/
	public static function declare(statement:TypedExpr):Void {
		switch (statement.expr) {
			case TVar(variable, init) if (init != null && !isDynamicType(variable.t) && isDynamic(init)):
				dynamicBackedLocals.set(variable.id, true);
			case _:
		}
	}

	/** Reports whether `expr` has a Dynamic type or reads from a Dynamic-backed local. **/
	public static function isDynamic(expr:TypedExpr):Bool {
		// A `haxe.Int32` read keeps its typed lowering, which wraps the result.
		return isDynamicType(expr.t) || (readsDynamicBackedLocal(expr) && TypeTools.toString(expr.t) != "haxe.Int32");
	}

	/**
		Reports a `Dynamic` type. `follow` resolves monomorphs, typedefs, and
		`Null<Dynamic>`, so the static type has no further case to cover.
	**/
	public static function isDynamicType(type:Null<Type>):Bool {
		return type != null && TypeTools.follow(type).match(TDynamic(_));
	}

	/**
		Only plain reads keep the Dynamic value: the local itself, a field of a
		structure, an indexed element, and transparent wrappers. The result of an
		operator or a call is a new value with the static type the typer proved.
	**/
	static function readsDynamicBackedLocal(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TLocal(variable): dynamicBackedLocals.exists(variable.id);
			case TField(target, FAnon(_) | FDynamic(_)): readsDynamicBackedLocal(target);
			case TArray(target, _): readsDynamicBackedLocal(target);
			case TParenthesis(inner) | TMeta(_, inner): readsDynamicBackedLocal(inner);
			case _: false;
		}
	}
}
#end
