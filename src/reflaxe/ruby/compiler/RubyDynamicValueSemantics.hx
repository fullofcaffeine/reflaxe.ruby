package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;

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
	parameters where the literal goes to a place whose parameter is `Dynamic`,
	or to a place that is `Dynamic` itself.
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

	/** Records the untyped parameters of the function literals that a method with the result type `result` returns. **/
	public static function declareReturned(result:Type, body:TypedExpr):Void {
		for (parameter in returnedParameters(result, body)) {
			dynamicBackedLocals.set(parameter.id, true);
		}
	}

	/**
		The parameters of the function literals in `expr` that receive a Dynamic
		value although their static type is a number or a String. The literal is
		the value of a declaration or an assignment, an argument, a result, or a
		part of an array or a structure. The place declares that parameter as
		`Dynamic`, or is `Dynamic` itself, so a caller can pass anything.

		A parameter of any other type is not listed. The operators do not infer
		those types, so the author wrote them, and code that trusts a type stays
		as it is.
	**/
	public static function untypedParameters(expr:TypedExpr):Array<TVar> {
		return switch (expr.expr) {
			case TVar(variable, init) if (init != null): literalParameters(variable.t, init);
			case TBinop(OpAssign, target, value): literalParameters(target.t, value);
			case TCall(callee, args) if (Lambda.exists(args, holdsFunction)):
				argumentParameters(callee.t, args).concat(genericParameters(callee, args));
			case TNew(classRef, params, args) if (Lambda.exists(args, holdsFunction)):
				var owner = RubyTypeSnapshots.classOf(classRef);
				owner.constructor == null ? [] : argumentParameters(TypeTools.applyTypeParameters(owner.constructor.get().type, owner.params, params), args);
			// The type of a literal is the type of its place, when the place has one.
			case TObjectDecl(_) | TArrayDecl(_) if (holdsFunction(expr)): literalParameters(expr.t, expr);
			case TFunction(literal): returnedParameters(literal.t, literal.expr);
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

	static function returnedParameters(result:Type, body:TypedExpr):Array<TVar> {
		var found:Array<TVar> = [];
		if (!isDynamicType(result) && !TypeTools.follow(result).match(TFun(_, _))) {
			return found;
		}
		function visit(part:TypedExpr):Void {
			switch (part.expr) {
				case TReturn(value) if (value != null):
					found = found.concat(literalParameters(result, value));
				// Its results are its own.
				case TFunction(_):
				case _:
					TypedExprTools.iter(part, visit);
			}
		}
		visit(body);
		return found;
	}

	/**
		The parameters that only the declaration of a generic `callee` shows. In
		`reduce(values, (a, b) -> a + b)` with `values:Array<Dynamic>`, Haxe gives
		the type parameter `T` the type `Int` from the `+`. A type parameter that
		an argument gives as `Dynamic` is `Dynamic` here.
	**/
	static function genericParameters(callee:TypedExpr, args:Array<TypedExpr>):Array<TVar> {
		var field = switch (callee.expr) {
			case TField(_, FStatic(_, ref) | FInstance(_, _, ref)): ref.get();
			case _: null;
		}
		if (field == null || field.params.length == 0) {
			return [];
		}
		return switch (TypeTools.follow(field.type)) {
			case TFun(places, _):
				var dynamicNames:Array<String> = [];
				for (index in 0...args.length) {
					if (index < places.length) {
						findDynamicParameters(places[index].t, args[index].t, dynamicNames);
					}
				}
				dynamicNames.length == 0 ? [] : argumentParameters(TypeTools.applyTypeParameters(field.type, field.params, [
					for (parameter in field.params)
						dynamicNames.contains(TypeTools.toString(parameter.t)) ? TDynamic(null) : parameter.t
				]), args);
			case _: [];
		}
	}

	/** Adds the names of the type parameters in `place` for which `given` has `Dynamic`. **/
	static function findDynamicParameters(place:Type, given:Type, found:Array<String>):Void {
		switch [place, TypeTools.follow(given)] {
			case [TInst(_.get().kind => KTypeParameter(_), _), TDynamic(_)]:
				found.push(TypeTools.toString(place));
			case [TInst(owner, inner), TInst(givenOwner, givenInner)] if (inner.length > 0 && owner.toString() == givenOwner.toString()):
				for (index in 0...inner.length) {
					findDynamicParameters(inner[index], givenInner[index], found);
				}
			case [
				TType(_.toString() => "Iterable", [item]),
				TInst(_.toString() => "Array" | "haxe.ds.List", [givenItem])
			]:
				findDynamicParameters(item, givenItem, found);
			case _:
		}
	}

	static function literalParameters(place:Type, value:TypedExpr):Array<TVar> {
		return switch (value.expr) {
			case TParenthesis(inner) | TMeta(_, inner): literalParameters(place, inner);
			// Haxe writes a cast to Dynamic when the place of a map value has no type yet.
			case TCast(inner, null): literalParameters(isDynamicType(value.t) ? value.t : place, inner);
			case TFunction(literal):
				switch (TypeTools.follow(place)) {
					case TFun(places, result): [
							for (index in 0...literal.args.length)
								if (index < places.length && isDynamicType(places[index].t) && isOperatorType(literal.args[index].v.t)) literal.args[index].v
						].concat(returnedParameters(result, literal.expr));
					case TDynamic(_): [for (argument in literal.args) if (isOperatorType(argument.v.t)) argument.v].concat(returnedParameters(place,
							literal.expr));
					case _: [];
				}
			case TObjectDecl(fields) if (holdsFunction(value)): [
					for (field in fields)
						for (parameter in literalParameters(partOf(place, field.name), field.expr))
							parameter
				];
			case TArrayDecl(items) if (holdsFunction(value)): [
					for (item in items)
						for (parameter in literalParameters(partOf(place, null), item))
							parameter
				];
			case _: [];
		}
	}

	/** The type of a field, or of an item when `field` is null, in a literal for `place`. **/
	static function partOf(place:Type, field:Null<String>):Type {
		return switch (TypeTools.follow(place)) {
			case TInst(_.toString() => "Array", [item]) if (field == null): item;
			case TAnonymous(_.get().fields => fields) if (field != null):
				Lambda.find(fields, declared -> declared.name == field)?.type ?? place;
			case _: place;
		}
	}

	/** True for a function literal, and for an array or a structure literal with one in it. **/
	static function holdsFunction(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TFunction(_): true;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): holdsFunction(inner);
			case TObjectDecl(fields): Lambda.exists(fields, field -> holdsFunction(field.expr));
			case TArrayDecl(items): Lambda.exists(items, holdsFunction);
			case _: false;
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
