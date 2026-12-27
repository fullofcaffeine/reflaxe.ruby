package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.ds.ObjectMap;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;

/** What the code around an expression does with its result. **/
private enum ReadUse {
	/** Keeps it, passes it on as `Dynamic`, or calls it. A function is a good result. **/
	Kept;

	/** Stores it where a function type is expected. **/
	NeedsFunction;

	/** Computes with it, or stores it where a known type that is no function is expected. **/
	NeedsValue;

	/** Makes text of it. The parts of an array or an object literal become text too. **/
	NeedsText;
}

/**
	Finds the members of untyped values that the code reads for their value.

	`d.count` on a `Dynamic` value is looked up by name. For a Ruby object that
	gives the Ruby method and does not run it, because Ruby cannot tell a
	variable from an action. That is right for `var action:Dynamic = d.save;`
	and wrong for `d.count == 2`, `"x" + d.name`, or `var n:Int = d.count;`: the
	operation gets a Ruby `Method`. Such a read uses `HXRuby.attribute_field`,
	which gives the value of a member that Ruby declares as data and never runs
	another method. The two helpers agree on every value that Haxe code can make.

	Haxe leaves no single mark for this. A conversion from `Dynamic` to a known
	type is a cast node in some places (`(d.count : Int)`) and no node in others
	(`var n:Int = d.count;`, an argument, a `return`). The one rule is therefore
	stated from the outside: `visit` walks a body once, before it is lowered,
	and carries what the surrounding code does with each result down to the
	member. The member needs its value when

	- it is an operand, a condition, a switch subject, an index, or a loop
	  subject;
	- the code reaches into it (`d.inner.name`, `d.items[0]`); or
	- it flows to a type that is known and is no function, or to one of the
	  library functions in `libraryUse`.

	A member that flows to a function type uses `HXRuby.function_field`: a Struct
	member that holds a function gives that function, and any other method is
	the function.

	It stays a plain lookup when it flows to `Dynamic` or a type parameter, when
	it is called, and when its result is not used.

	The typed nodes are the keys, as in RubyArrayIndexLowering: the compiler
	lowers the trees that it passes here, so nothing is rebuilt or marked.
**/
class RubyValueReads {
	/** The names of the locals in `isValueTemporary`. **/
	static final VALUE_TEMPORARY = ~/^(tmp|_g[0-9]*|fh|base)$/;

	static var reads:ObjectMap<TypedExpr, RubyRuntimeHelper> = new ObjectMap();

	/** Forgets the typed nodes of a finished build, which a compilation server would keep. **/
	public static function reset():Void {
		reads = new ObjectMap();
	}

	/** Finds the reads in the methods of one class, and the untyped parameters of the function literals that they return. Call it before the class is lowered. **/
	public static function observeMethods(methods:Array<ClassFuncData>):Void {
		for (method in methods) {
			if (method.expr != null) {
				RubyDynamicValueSemantics.declareReturned(method.ret, method.expr);
			}
			if (method.expr != null && hasUntypedRead(method.expr)) {
				visit(method.expr, Kept, method.ret);
			}
		}
	}

	/** Finds the reads in the initial value of a variable of type `type`, and the untyped parameters of a function literal. Gives the value back. **/
	public static function initialValue(value:TypedExpr, type:Type):TypedExpr {
		RubyDynamicValueSemantics.declareFunction(type, value);
		if (hasUntypedRead(value)) {
			visit(value, useAs(type), type);
		}
		return value;
	}

	/** The helper that gives what the code needs from a member of an untyped value, or null for a plain lookup. **/
	public static function neededReader(read:TypedExpr):Null<RubyRuntimeHelper> {
		return reads.get(read);
	}

	/** Most bodies have no untyped member. This check reads no types, so they cost one short walk. **/
	static function hasUntypedRead(expr:TypedExpr):Bool {
		var found = false;
		function search(part:TypedExpr):Void {
			if (!found) {
				switch (part.expr) {
					case TField(_, FDynamic(_)):
						found = true;
					case _:
						TypedExprTools.iter(part, search);
				}
			}
		}
		search(expr);
		return found;
	}

	/** Walks `expr`, whose result the surrounding code uses as `use`. `returnType` is the result type of the function around it. **/
	static function visit(expr:TypedExpr, use:ReadUse, returnType:Type):Void {
		function kept(part:TypedExpr):Void {
			visit(part, Kept, returnType);
		}
		function value(part:TypedExpr):Void {
			visit(part, NeedsValue, returnType);
		}
		switch (expr.expr) {
			case TField(target, access):
				if (use != Kept && access.match(FDynamic(_))) {
					reads.set(expr, use == NeedsFunction ? RubyRuntimeHelper.FunctionField : RubyRuntimeHelper.AttributeField);
				}
				// `d.name.call()` runs the method `name` of a Ruby object. `call` is
				// no member of a Haxe value.
				visit(target, access.match(FDynamic("call")) ? Kept : NeedsValue, returnType);
			case TParenthesis(inner) | TMeta(_, inner):
				visit(inner, use, returnType);
			case TCast(inner, _):
				visit(inner, useOf(expr, use), returnType);
			case TBinop(OpAssign, target, assigned):
				kept(target);
				visit(assigned, useAs(target.t), returnType);
			case TBinop(OpAssignOp(_), target, operand):
				// RubyPlaceLowering reads the current value of the target.
				kept(target);
				value(operand);
			// `d.save == action` compares functions, so the member stays one.
			case TBinop(OpEq | OpNotEq, left, right) if (isFunction(left.t) || isFunction(right.t)):
				var compared = useAs(isFunction(left.t) ? left.t : right.t);
				visit(left, compared, returnType);
				visit(right, compared, returnType);
			case TUnop(OpIncrement | OpDecrement, _, target):
				kept(target);
			case TBinop(_, _, _) | TUnop(_, _, _) | TArray(_, _) | TEnumParameter(_, _, _) | TEnumIndex(_) | TThrow(_):
				TypedExprTools.iter(expr, value);
			case TCall(callee, args):
				kept(callee);
				var uses = libraryUse(callee) ?? parameterUses(callee.t, args.length);
				visitArguments(args, uses, returnType);
			case TNew(classRef, params, args):
				visitArguments(args, constructorUses(classRef.get(), params, args.length), returnType);
			case TArrayDecl(values):
				var element = use == NeedsText ? NeedsText : elementUse(expr.t);
				for (item in values) {
					visit(item, element, returnType);
				}
			case TObjectDecl(fields):
				for (field in fields) {
					visit(field.expr, use == NeedsText ? NeedsText : fieldUse(expr.t, field.name), returnType);
				}
			case TVar(variable, init):
				if (init != null) {
					visit(init, isValueTemporary(expr, variable, init) ? NeedsValue : useAs(variable.t), returnType);
				}
			case TReturn(result):
				if (result != null) {
					visit(result, useAs(returnType), returnType);
				}
			case TFunction(fn):
				visit(fn.expr, Kept, fn.t);
			case TBlock(statements):
				for (index => statement in statements) {
					visit(statement, index == statements.length - 1 ? useOf(expr, use) : Kept, returnType);
				}
			case TIf(condition, present, absent):
				value(condition);
				var result = useOf(expr, use);
				visit(present, result, returnType);
				if (absent != null) {
					visit(absent, result, returnType);
				}
			case TSwitch(subject, cases, fallback):
				value(subject);
				var result = useOf(expr, use);
				for (item in cases) {
					for (candidate in item.values) {
						value(candidate);
					}
					visit(item.expr, result, returnType);
				}
				if (fallback != null) {
					visit(fallback, result, returnType);
				}
			case TTry(body, catches):
				var result = useOf(expr, use);
				visit(body, result, returnType);
				for (item in catches) {
					visit(item.expr, result, returnType);
				}
			case TWhile(subject, body, _) | TFor(_, subject, body):
				value(subject);
				kept(body);
			case TConst(_) | TLocal(_) | TTypeExpr(_) | TIdent(_) | TBreak | TContinue:
		}
	}

	static function visitArguments(args:Array<TypedExpr>, uses:Array<ReadUse>, returnType:Type):Void {
		for (index => arg in args) {
			visit(arg, uses[index] ?? Kept, returnType);
		}
	}

	/** A place of a known type needs the value, or the function. **/
	static function useAs(type:Type):ReadUse {
		return
			RubyReflectiveFieldSemantics.holdsOnlyValues(type) ? NeedsValue : RubyReflectiveFieldSemantics.readerOf(type) == FunctionField ? NeedsFunction : Kept;
	}

	/**
		The use of the result of `expr`, a cast or a branching expression. Its own
		type decides when it is known: `(d.count : Int)` needs the value also where
		the result goes to a `Dynamic` place, and `(d.save : Void->Bool)` needs the
		function. Else the surrounding code decides.
	**/
	static function useOf(expr:TypedExpr, use:ReadUse):ReadUse {
		return isFunction(expr.t) || use == Kept ? useAs(expr.t) : use;
	}

	static function isFunction(type:Type):Bool {
		return TypeTools.followWithAbstracts(type).match(TFun(_, _));
	}

	/**
		Reports a local that Haxe made to hold a value that the code then uses:

		- `tmp` for `d.name ?? "none"` and `d.inner?.name`, which it compares with
		  null;
		- `_g`, `_g1`, ... for the subjects of a `switch`; and
		- `fh` and `base` for the receiver of a compound write (`d.inner.name +=
		  "!"`, `d.items[0] += 1`).

		Such a declaration has the source position of its value. A `var` that the
		author wrote starts at the keyword, so `var tmp:Dynamic = d.save;` keeps
		the method.
	**/
	static function isValueTemporary(declaration:TypedExpr, variable:TVar, init:TypedExpr):Bool {
		return VALUE_TEMPORARY.match(variable.name) && Std.string(declaration.pos) == Std.string(init.pos);
	}

	/**
		The use of each argument of a library function that takes `Dynamic` and
		looks at the value, or null for any other function.

		These functions make text of their argument, test its type, order it, or
		reach into it (`Reflect.field(d.inner, "name")` is `d.inner.name`). A
		function that tells the author what a plain read gave
		(`Reflect.isFunction`, `Reflect.compareMethods`, `Type.typeof`) is not one.
	**/
	static function libraryUse(callee:TypedExpr):Null<Array<ReadUse>> {
		return switch (callee.expr) {
			case TField(_, FStatic(owner, field)):
				switch (TypeTools.toString(TInst(owner, [])) + "." + field.get().name) {
					case "Std.string" | "Sys.print" | "Sys.println" | "haxe.Json.stringify" | "haxe.format.JsonPrinter.print": [NeedsText];
					case "haxe.Log.trace": [NeedsText, NeedsText];
					case "Std.isOfType" | "Std.is" | "Std.downcast": [NeedsValue];
					case "Reflect.compare": [NeedsValue, NeedsValue];
					case "Reflect.field" | "Reflect.hasField" | "Reflect.getProperty" | "Reflect.fields" | "Reflect.copy" | "Reflect.deleteField" |
						"Reflect.setField" | "Reflect.setProperty" | "Reflect.callMethod":
						[NeedsValue];
					case _: null;
				}
			case TField(_, FInstance(owner, _, field)) if (field.get().name == "add" && owner.toString() == "StringBuf"): [NeedsText];
			case _: null;
		}
	}

	/** The use of `count` arguments by a function of type `callee`. A `haxe.Rest` parameter takes the remaining ones. **/
	static function parameterUses(callee:Type, count:Int):Array<ReadUse> {
		return switch (TypeTools.follow(callee)) {
			case TFun(params, _): [
					for (index in 0...count)
						if (index < params.length - 1) useAs(params[index].t) else if (params.length > 0) lastUse(params[params.length - 1].t,
							index - params.length + 1) else Kept
				];
			case TInst(classRef, params): constructorUses(classRef.get(), params, count);
			case _: [];
		}
	}

	/** The use of the argument `offset` places after the last parameter, of type `type`. **/
	static function lastUse(type:Type, offset:Int):ReadUse {
		return switch (TypeTools.follow(type)) {
			case TAbstract(_.toString() => "haxe.Rest", [element]): useAs(element);
			case _: offset == 0 ? useAs(type) : Kept;
		}
	}

	/** The arguments of `new C(...)` and of `super(...)`. A class without its own constructor uses the inherited one. **/
	static function constructorUses(owner:ClassType, params:Array<Type>, count:Int):Array<ReadUse> {
		if (owner.constructor != null) {
			return parameterUses(TypeTools.applyTypeParameters(owner.constructor.get().type, owner.params, params), count);
		}
		return owner.superClass == null ? [] : constructorUses(owner.superClass.t.get(), [
			for (param in owner.superClass.params)
				TypeTools.applyTypeParameters(param, owner.params, params)
		], count);
	}

	static function elementUse(array:Type):ReadUse {
		return switch (TypeTools.follow(array)) {
			case TInst(_, [element]): useAs(element);
			case _: Kept;
		}
	}

	static function fieldUse(structure:Type, name:String):ReadUse {
		return switch (TypeTools.follow(structure)) {
			case TAnonymous(_.get().fields => fields):
				for (field in fields) {
					if (field.name == name) {
						return useAs(field.type);
					}
				}
				Kept;
			case _: Kept;
		}
	}
}
#end
