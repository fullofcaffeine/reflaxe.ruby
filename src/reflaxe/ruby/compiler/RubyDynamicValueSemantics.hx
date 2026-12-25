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

	A parameter of a function literal is the other place where the static type
	comes from the operator. In `var f:Dynamic->Dynamic = x -> x + 1` Haxe types
	`x` as `Int`, and `f("q")` is `q1`. `untypedParameters` finds those
	parameters where the literal goes to a place whose parameter is `Dynamic`.
**/
class RubyDynamicValueSemantics {
	/** Locals initialized from a Dynamic value without a Dynamic type of their own, by variable id. **/
	static var dynamicBackedLocals:Map<Int, Bool> = [];

	/** Locals whose initial value is Dynamic only for `isDynamicOperand`: behind a cast or in one branch. **/
	static var dynamicOperandLocals:Map<Int, Bool> = [];

	/** Clears request-local facts; variable ids are only unique in one compilation. **/
	public static function reset():Void {
		dynamicBackedLocals = [];
		dynamicOperandLocals = [];
	}

	/**
		Records the local declared by `statement` when its initial value is
		Dynamic and its own type is not, and the untyped parameters of a function
		literal that it stores.

		Call this before lowering the statement. Haxe declares a local before its
		uses, so every later read sees the fact.
	**/
	public static function declare(statement:TypedExpr):Void {
		declareParameters(statement);
		switch (statement.expr) {
			case TVar(variable, init) if (init != null && !isDynamicType(variable.t) && isDynamic(init)):
				dynamicBackedLocals.set(variable.id, true);
			case TVar(variable, init) if (init != null && !isDynamicType(variable.t) && isDynamicOperand(init)):
				dynamicOperandLocals.set(variable.id, true);
			case _:
		}
	}

	/** Records the parameters that `untypedParameters` finds. Call this before lowering `expr`. **/
	public static function declareParameters(expr:TypedExpr):Void {
		for (parameter in untypedParameters(expr)) {
			dynamicBackedLocals.set(parameter.id, true);
		}
	}

	/** Records the untyped parameters of `value` when it is a function literal, for a place of type `place`. **/
	public static function declareFunction(place:Type, value:TypedExpr):Void {
		for (parameter in literalParameters(place, value)) {
			dynamicBackedLocals.set(parameter.id, true);
		}
	}

	/**
		The parameters of the function literals in `expr` that receive a Dynamic
		value although their static type is a number or a String: the literal is
		the value of a declaration or an assignment, or an argument, and the
		place declares that parameter as `Dynamic`.

		A parameter of any other type is not listed. The operators do not infer
		those types, so the author wrote them, and code that trusts a type stays
		as it is.
	**/
	public static function untypedParameters(expr:TypedExpr):Array<TVar> {
		return switch (expr.expr) {
			case TVar(variable, init) if (init != null): literalParameters(variable.t, init);
			case TBinop(OpAssign, target, value): literalParameters(target.t, value);
			case TCall(callee, args) if (Lambda.exists(args, arg -> functionLiteral(arg) != null)):
				argumentParameters(callee.t, args);
			case TNew(classRef, params, args) if (Lambda.exists(args, arg -> functionLiteral(arg) != null)):
				var owner = RubyTypeSnapshots.classOf(classRef);
				owner.constructor == null ? [] : argumentParameters(TypeTools.applyTypeParameters(owner.constructor.get().type, owner.params, params), args);
			case _: [];
		}
	}

	static function argumentParameters(callee:Type, args:Array<TypedExpr>):Array<TVar> {
		return switch (TypeTools.follow(callee)) {
			case TFun(places, _): [
					for (index in 0...args.length)
						if (index < places.length) for (parameter in literalParameters(places[index].t, args[index])) parameter
				];
			case _: [];
		}
	}

	static function literalParameters(place:Type, value:TypedExpr):Array<TVar> {
		var literal = functionLiteral(value);
		if (literal == null) {
			return [];
		}
		return switch (TypeTools.follow(place)) {
			case TFun(places, _): [
					for (index in 0...literal.args.length)
						if (index < places.length && isDynamicType(places[index].t) && isOperatorType(literal.args[index].v.t)) literal.args[index].v
				];
			case _: [];
		}
	}

	static function functionLiteral(expr:TypedExpr):Null<TFunc> {
		return switch (expr.expr) {
			case TFunction(literal): literal;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): functionLiteral(inner);
			case _: null;
		}
	}

	/** The types that an operator gives to an operand of an unknown type. **/
	static function isOperatorType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(_.toString() => name, []): name == "String";
			case TAbstract(_.toString() => name, []): name == "Int" || name == "Float";
			case _: false;
		}
	}

	/** Reports whether `expr` has a Dynamic type or reads from a Dynamic-backed local. **/
	public static function isDynamic(expr:TypedExpr):Bool {
		// A `haxe.Int32` read keeps its typed lowering, which wraps the result.
		return isDynamicType(expr.t) || (readsDynamicBackedLocal(expr) && TypeTools.toString(expr.t) != "haxe.Int32");
	}

	/**
		Reports whether an operand of `+` can hold any value although its static
		type names one. This is `isDynamic`, and more shapes that keep the value: an
		unchecked `TCast` of a Dynamic value, a conditional with such a branch, and
		a sum with such an operand. Haxe itself writes the first one: with `m:Map<String, Dynamic>`,
		`m["a"] + 1` is `(cast m.get("a") : Int) + 1`. A type that Haxe never
		resolved counts too: `m["a"]` has one inside an argument list.

		A field read does not ask this question. There, an unchecked cast is the
		promise of the author that the value has the type
		(`RubyStructureFieldAccess`).
	**/
	public static function isDynamicOperand(expr:TypedExpr):Bool {
		return isDynamic(expr) || isUnresolvedType(expr.t) || (keepsDynamicValue(expr) && TypeTools.toString(expr.t) != "haxe.Int32");
	}

	static function isUnresolvedType(type:Null<Type>):Bool {
		return type != null && TypeTools.follow(type).match(TMono(_));
	}

	static function keepsDynamicValue(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TLocal(variable): dynamicOperandLocals.exists(variable.id);
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): isDynamicOperand(inner);
			case TIf(_, whenTrue, whenFalse) if (whenFalse != null): isDynamicOperand(whenTrue) || isDynamicOperand(whenFalse);
			// `d.a + 1 + 2`: the first sum is a String when `d.a` is one.
			case TBinop(OpAdd, left, right): isDynamicOperand(left) || isDynamicOperand(right);
			case _: false;
		}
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
