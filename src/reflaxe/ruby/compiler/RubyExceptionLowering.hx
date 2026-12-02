package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TVar;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyRescueClause;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.ast.RubyRuntimePlan;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;

/** Structural exception output plus the exact HXRuby core-use count it owns. **/
typedef RubyExceptionLoweringResult = {
	var expr:RubyExpr;
	var coreRuntimeUseCount:Int;
}

private typedef RubyCatchDispatch = {
	var body:Array<RubyStatement>;
	var coreRuntimeUseCount:Int;
}

/**
	Owns the vertical Haxe-to-Ruby exception boundary.

	Reflaxe supplies pre-filter typed catches, so Ruby rescue syntax alone cannot
	represent Haxe source-order type dispatch over values that are not Ruby
	exceptions. `haxe.Exception` and its subclasses are Ruby error classes
	(`HxException`), so those are raised and rescued natively; every other
	throw and catch goes through the `HxValueException` carrier. This module
	retains those source facts only while it builds ordinary RubyAST. Its
	callbacks keep expression
	compilation, local allocation, and target type naming under the orchestration
	context that already owns them; the returned count lets that context register
	per-file HXRuby core requirements without hidden module state.
**/
class RubyExceptionLowering {
	public static function compileTry(tryExpr:TypedExpr, catches:Array<{v:TVar, expr:TypedExpr}>, compileBody:TypedExpr->Array<RubyStatement>,
			localName:TVar->String, allocateLocal:String->String, rubyTypeName:Type->Null<String>):RubyExceptionLoweringResult {
		if (catches == null || catches.length == 0) {
			Context.error("RubyHx received a typed try expression without a catch arm.", tryExpr.pos);
			return {expr: RubyNil, coreRuntimeUseCount: 0};
		}

		// A leading run of catches by a haxe.Exception subclass needs no dispatch:
		// Ruby tries rescue clauses in source order and `rescue MyError => error`
		// already binds the raised object. The first catch that Ruby cannot test
		// by class starts the general clause below.
		var nativeCount = 0;
		while (nativeCount < catches.length && isHaxeExceptionSubclassType(catches[nativeCount].v.t)) {
			nativeCount++;
		}
		var dispatched = catches.slice(nativeCount);
		var exceptionName = dispatched.length == 0 ? null : allocateLocal("haxe_exception");
		// Only an untyped catch or a catch of a type that is not an exception reads
		// the value carried by a ValueException.
		var thrownName = Lambda.exists(dispatched, current -> !isHaxeExceptionType(current.v.t)) ? allocateLocal("haxe_thrown") : null;
		var body = compileBody(tryExpr);
		var rescues:Array<RubyRescueClause> = [];
		for (current in catches.slice(0, nativeCount)) {
			rescues.push({
				exceptionClasses: [catchTypeName(current, rubyTypeName)],
				binding: localName(current.v),
				body: compileBody(current.expr)
			});
		}
		if (exceptionName == null) {
			return {expr: RubyBeginRescue(body, rescues), coreRuntimeUseCount: 0};
		}

		var exceptionValue = RubyLocal(exceptionName);
		var thrownValue = thrownName == null ? exceptionValue : RubyLocal(thrownName);
		var dispatch = compileCatchDispatch(dispatched, 0, exceptionValue, thrownValue, compileBody, localName, rubyTypeName);
		var rescueBody:Array<RubyStatement> = [];
		if (thrownName != null) {
			rescueBody.push(RubyAssign(thrownValue,
				RubyConditional(RubyCall(exceptionValue, "is_a?", [RubyLocal("HxValueException")]), RubyMember(exceptionValue, "value"), exceptionValue)));
		}
		rescues.push({
			exceptionClasses: ["StandardError"],
			binding: exceptionName,
			body: rescueBody.concat(dispatch.body)
		});
		return {
			expr: RubyBeginRescue(body, rescues),
			coreRuntimeUseCount: dispatch.coreRuntimeUseCount
		};
	}

	/**
		Builds a structural raise. A freshly constructed haxe.Exception is already
		a Ruby exception object, so it is raised directly. Every other value goes
		through the closed runtime intent, which carries a value that is not an
		exception and preserves the identity of a rethrown one.
	**/
	public static function compileThrow(thrown:TypedExpr, compileExpr:TypedExpr->RubyExpr):RubyExceptionLoweringResult {
		var value = compileExpr(thrown);
		return {
			expr: RubyRaise(constructsHaxeException(thrown) ? value : runtimeCall(RubyRuntimeHelper.ExceptionWrap, [value])),
			coreRuntimeUseCount: 0
		};
	}

	/**
		Binds Haxe's own `haxe.Exception` extern to the runtime class.

		The Haxe typer loads `std/haxe/Exception.hx` before an init macro can add
		the staged Ruby std classpath, so a file in `std/ruby/_std` cannot replace
		it. That extern already declares the full API, so the bridge only adds the
		`@:native` name that every Ruby naming path reads: `new haxe.Exception(m)`
		emits `HxException.new(m)` and a subclass emits `class MyError <
		HxException`. `runtime/hxruby/hx_exception.rb` implements the members.
	**/
	public static function bridgeStdException():Void {
		#if macro
		Context.onAfterInitMacros(() -> switch (Context.getType("haxe.Exception")) {
			case TInst(classRef, _):
				var classType = classRef.get();
				if (!classType.meta.has(":native")) {
					classType.meta.add(":native", [macro "HxException"], classType.pos);
				}
			case _:
		});
		#end
	}

	/** True for `haxe.Exception` and each class that extends it. **/
	public static function isHaxeExceptionClass(classType:ClassType):Bool {
		var cursor:Null<ClassType> = classType;
		while (cursor != null) {
			if (isStdExceptionClass(cursor)) {
				return true;
			}
			cursor = cursor.superClass == null ? null : cursor.superClass.t.get();
		}
		return false;
	}

	/**
		Haxe applies `@:native` paths before Reflaxe receives the typed tree, so
		the bridged std extern arrives as the top-level extern `HxException`.
		The source path is kept for a tree that was typed without the bridge.
	**/
	static function isStdExceptionClass(classType:ClassType):Bool {
		if (!classType.isExtern) {
			return false;
		}
		return switch (classType.pack.concat([classType.name]).join(".")) {
			case "HxException" | "haxe.Exception": true;
			case _: false;
		}
	}

	static function compileCatchDispatch(catches:Array<{v:TVar, expr:TypedExpr}>, index:Int, exceptionValue:RubyExpr, thrownValue:RubyExpr,
			compileBody:TypedExpr->Array<RubyStatement>, localName:TVar->String, rubyTypeName:Type->Null<String>):RubyCatchDispatch {
		if (index >= catches.length) {
			return {
				body: [RubyExprStatement(RubyRaise())],
				coreRuntimeUseCount: 0
			};
		}
		var current = catches[index];
		var catchesHaxeException = isExactHaxeExceptionType(current.v.t);
		var catchesExceptionSubclass = isHaxeExceptionSubclassType(current.v.t);
		var catchesAnything = isDynamicType(current.v.t) || catchesHaxeException;
		// Unlike the unwrapped value wildcard, haxe.Exception is a typed facade.
		// Native Ruby errors need a carrier exposing get_message while retaining
		// the original exception for an identity-preserving explicit rethrow.
		// A haxe.Exception subclass is matched against the raised object itself,
		// so `catch (e:haxe.ValueException)` receives the carrier, not its value.
		var bindingValue = catchesHaxeException ? runtimeCall(RubyRuntimeHelper.ExceptionCaught,
			[exceptionValue]) : (catchesExceptionSubclass ? exceptionValue : thrownValue);
		var body:Array<RubyStatement> = [RubyAssign(RubyLocal(localName(current.v)), bindingValue)];
		body = body.concat(compileBody(current.expr));
		if (catchesAnything) {
			return {body: body, coreRuntimeUseCount: 0};
		}

		var typeName = catchTypeName(current, rubyTypeName);
		var remaining = compileCatchDispatch(catches, index + 1, exceptionValue, thrownValue, compileBody, localName, rubyTypeName);
		if (catchesExceptionSubclass) {
			return {
				body: [
					RubyIfStmt(RubyCall(exceptionValue, "is_a?", [RubyLocal(typeName)]), body, remaining.body)
				],
				coreRuntimeUseCount: remaining.coreRuntimeUseCount
			};
		}
		return {
			body: [
				RubyIfStmt(runtimeCall(RubyRuntimeHelper.IsOfType, [thrownValue, RubyLocal(typeName)]), body, remaining.body)
			],
			coreRuntimeUseCount: 1 + remaining.coreRuntimeUseCount
		};
	}

	/** Resolves the Ruby constant a catch arm tests, or reports the arm. **/
	static function catchTypeName(current:{v:TVar, expr:TypedExpr}, rubyTypeName:Type->Null<String>):String {
		var name = rubyTypeName(current.v.t);
		if (name == null) {
			Context.error("RubyHx cannot resolve catch type `" + TypeTools.toString(current.v.t) + "` to a Ruby runtime type.", current.expr.pos);
			return "StandardError";
		}
		return name;
	}

	static function constructsHaxeException(thrown:TypedExpr):Bool {
		return switch (thrown.expr) {
			case TParenthesis(inner) | TMeta(_, inner): constructsHaxeException(inner);
			case TNew(classRef, _, _): isHaxeExceptionClass(classRef.get());
			case _: false;
		}
	}

	static function runtimeCall(helper:RubyRuntimeHelper, args:Array<RubyExpr>):RubyExpr {
		return RubyRuntimeCall(RubyRuntimePlan.select(helper), args);
	}

	static function isDynamicType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TDynamic(_): true;
			case _: false;
		}
	}

	static function isExactHaxeExceptionType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _): isStdExceptionClass(classRef.get());
			case _: false;
		}
	}

	static function isHaxeExceptionType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _): isHaxeExceptionClass(classRef.get());
			case _: false;
		}
	}

	static function isHaxeExceptionSubclassType(type:Type):Bool {
		return isHaxeExceptionType(type) && !isExactHaxeExceptionType(type);
	}
}
#end
