package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.Type.FieldAccess;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.ast.RubyAST.RubyCallArgument;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;
import reflaxe.ruby.compiler.RubyPlaceLowering.RubyPlaceRuntime;

/**
	Lowers the calls whose target Ruby cannot see from a method name: a function
	value, a member of an untyped value, and a method of a structure type.

	A call through a known function type is `f.call(args)`, because Haxe proved
	the number of arguments. A call without one has the count of the source, and
	the function can want more: Haxe then passes null, and Ruby raises. Such a
	call asks hxruby for a function that accepts the count, and `HXRuby.callable`
	has the one rule. Only that call pays for the question.
**/
class RubyFunctionCalls {
	static var moduleTypes:Array<ModuleType> = [];

	/** The field names of each object literal that has a function field. Built on the first question. **/
	static var literals:Null<Array<Map<String, Bool>>> = null;

	/** The answer of `literalHas` for each set of names. **/
	static var verdicts:Map<String, Bool> = [];

	/** Takes the types of this build and drops the facts of the previous one; called once per build. **/
	public static function useTypes(types:Array<ModuleType>):Void {
		moduleTypes = types;
		literals = null;
		verdicts = [];
	}

	/**
		Reports a callee without a static function type. An element of a `Dynamic`
		value is one too: for `list[0](1)` Haxe infers a function type from the
		arguments of the call, which says nothing about the function.
	**/
	public static function isUntyped(callee:TypedExpr):Bool {
		return switch (callee.expr) {
			case TParenthesis(inner) | TMeta(_, inner): isUntyped(inner);
			case TArray(target, _) if (RubyDynamicValueSemantics.isDynamicType(target.t)): true;
			case _: !TypeTools.followWithAbstracts(callee.t).match(TFun(_, _));
		}
	}

	/**
		`callee(params)` where the callee is a value. A final `haxe.Rest` argument
		stays separate Ruby arguments; `restSource` finds its values.
	**/
	public static function valueCall(callee:TypedExpr, params:Array<TypedExpr>, compile:TypedExpr->RubyExpr, restSource:TypedExpr->TypedExpr,
			runtime:RubyPlaceRuntime):RubyExpr {
		var functionArgs = switch (TypeTools.follow(callee.t)) {
			case TFun(args, _): args;
			case _: [];
		}
		if (functionArgs.length == 0 || !RubyCallableShape.isRestType(functionArgs[functionArgs.length - 1].t)) {
			var called = compile(callee);
			return RubyCall(isUntyped(callee) ? RubyPlaceLowering.calledValue(called, params.length, runtime) : called, "call",
				[for (param in params) compile(param)]);
		}
		var restIndex = functionArgs.length - 1;
		var args:Array<RubyCallArgument> = [for (param in params.slice(0, restIndex)) RubyPositionalArgument(compile(param))];
		var restParams = params.slice(restIndex);
		if (restParams.length == 1 && RubyCallableShape.isRestType(restParams[0].t)) {
			var source = restSource(restParams[0]);
			switch (source.expr) {
				case TArrayDecl(values):
					for (value in values) {
						args.push(RubyPositionalArgument(compile(value)));
					}
				case _:
					args.push(RubySplatArgument(compile(source)));
			}
		} else {
			for (param in restParams) {
				args.push(RubyPositionalArgument(compile(param)));
			}
		}
		return RubyCallableCall(compile(callee), "call", args);
	}

	/**
		`target.method(args)`, where `method` is the Ruby name of a declared method.

		A structure type can declare the method (`{function run(x:Int):Int;}`,
		`Iterator<T>`). Its value is then an object with that method, which Ruby
		calls directly, or an object literal, which is a Hash with a function under
		the Haxe name. The compiler looks for literals that fit in the whole
		program. Without one the call stays direct, so a program that never writes
		`{hasNext: ..., next: ...}` pays nothing in its loops.
	**/
	public static function methodCall(target:TypedExpr, access:FieldAccess, receiver:RubyExpr, method:String, args:Array<RubyExpr>,
			runtime:RubyPlaceRuntime):RubyExpr {
		var called = switch (access) {
			case FAnon(fieldRef) if (fitsLiteral(target.t, fieldRef.toString())):
				runtime(RubyRuntimeHelper.MethodReceiver, [receiver, RubyString(fieldRef.toString())]);
			case _: receiver;
		}
		return RubyCall(called, method, args);
	}

	/** True when the program has an object literal that can be a value of the structure `type` and has the member `name`. **/
	public static function fitsLiteral(type:Type, name:String):Bool {
		return literalHas(requiredNames(type, name));
	}

	/** The called name and the names that every value of the structure `type` has. **/
	static function requiredNames(type:Type, called:String):Array<String> {
		var names = switch (TypeTools.follow(type)) {
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]): requiredNames(inner, called);
			case TAnonymous(anonRef): [
					for (field in anonRef.get().fields)
						if (!field.meta.has(":optional")) field.name
				];
			case _: [];
		}
		if (!names.contains(called)) {
			names.push(called);
		}
		names.sort((left, right) -> left < right ? -1 : (left > right ? 1 : 0));
		return names;
	}

	static function literalHas(names:Array<String>):Bool {
		var key = names.join(",");
		var verdict = verdicts.get(key);
		if (verdict == null) {
			var shapes = literals ?? (literals = collectLiterals());
			verdict = Lambda.exists(shapes, shape -> Lambda.foreach(names, name -> shape.exists(name)));
			verdicts.set(key, verdict);
		}
		return verdict;
	}

	static function collectLiterals():Array<Map<String, Bool>> {
		var found:Array<Map<String, Bool>> = [];
		function search(expr:TypedExpr):Void {
			switch (expr.expr) {
				case TObjectDecl(fields) if (Lambda.exists(fields, field -> !RubyReflectiveFieldSemantics.holdsOnlyValues(field.expr.t))):
					found.push([for (field in fields) field.name => true]);
				case _:
			}
			TypedExprTools.iter(expr, search);
		}
		for (moduleType in moduleTypes) {
			switch (moduleType) {
				case TClassDecl(RubyTypeSnapshots.classOf(_) => classType) if (!classType.isExtern):
					var fields = classType.statics.get().concat(classType.fields.get());
					if (classType.constructor != null) {
						fields.push(classType.constructor.get());
					}
					for (body in [for (field in fields) field.expr()].concat([classType.init])) {
						if (body != null) {
							search(body);
						}
					}
				case _:
			}
		}
		return found;
	}
}
#end
