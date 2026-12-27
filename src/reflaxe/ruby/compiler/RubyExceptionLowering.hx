package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TVar;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyRescueClause;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.ast.RubyRuntimePlan;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;
import reflaxe.ruby.compiler.RubyErasedTypeUses;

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
		var reads = valueReads(dispatched);
		var exceptionName = reads.exception > 0 ? allocateLocal("haxe_exception") : null;
		// The value carried by a ValueException gets a local when a type test or
		// more than one binding reads it; a single binding takes the expression.
		var thrownName = reads.thrown > 1 || reads.thrownTests > 0 ? allocateLocal("haxe_thrown") : null;
		var body = compileBody(tryExpr);
		var rescues:Array<RubyRescueClause> = [];
		for (current in catches.slice(0, nativeCount)) {
			rescues.push({
				exceptionClasses: [catchTypeName(current, rubyTypeName)],
				binding: isRead(current) ? localName(current.v) : null,
				body: compileBody(current.expr)
			});
		}
		if (dispatched.length == 0) {
			return {expr: RubyBeginRescue(body, rescues), coreRuntimeUseCount: 0};
		}

		// With no reads `exceptionName` is null and nothing prints this local.
		var exceptionValue = RubyLocal(exceptionName ?? "haxe_exception");
		var carried = RubyConditional(RubyCall(exceptionValue, "is_a?", [RubyLocal("HxValueException")]), RubyMember(exceptionValue, "value"), exceptionValue);
		var thrownValue = thrownName == null ? carried : RubyLocal(thrownName);
		var dispatch = compileCatchDispatch(dispatched, 0, exceptionValue, thrownValue, compileBody, localName, rubyTypeName);
		var rescueBody:Array<RubyStatement> = [];
		if (thrownName != null) {
			rescueBody.push(RubyAssign(thrownValue, carried));
		}
		rescues.push({
			exceptionClasses: ["StandardError"].concat(namedOutsideStandardError(dispatched, rubyTypeName)),
			binding: exceptionName,
			body: rescueBody.concat(dispatch.body)
		});
		return {
			expr: RubyBeginRescue(body, rescues),
			coreRuntimeUseCount: dispatch.coreRuntimeUseCount
		};
	}

	/**
		The Ruby exceptions outside `StandardError` that a catch names, each once.

		A wildcard does not catch them: it would stop `exit`, Ctrl-C, and
		the timeouts of a web server. A catch of an extern that extends
		`ruby.Exception` asks for one of them, so the clause must rescue it too.
	**/
	static function namedOutsideStandardError(dispatched:Array<{v:TVar, expr:TypedExpr}>, rubyTypeName:Type->Null<String>):Array<String> {
		var names:Array<String> = [];
		for (current in dispatched) {
			if (isOutsideStandardError(current.v.t)) {
				var name = catchTypeName(current, rubyTypeName);
				if (names.indexOf(name) == -1) {
					names.push(name);
				}
			}
		}
		return names;
	}

	static function isOutsideStandardError(type:Type):Bool {
		var cursor:Null<ClassType> = switch (TypeTools.follow(type)) {
			case TInst(classRef, _): RubyTypeSnapshots.classOf(classRef);
			case _: null;
		};
		while (cursor != null) {
			if (cursor.module == "ruby.StandardError") {
				return false;
			}
			if (cursor.module == "ruby.Exception") {
				return true;
			}
			cursor = cursor.superClass == null ? null : RubyTypeSnapshots.classOf(cursor.superClass.t);
		}
		return false;
	}

	/**
		Counts how often the general rescue clause reads the raised object and the
		value that a ValueException carries, over the catches that it can reach.
		A catch of a type that is not an exception tests the carried value; a
		catch of a `haxe.Exception` subclass tests the raised object. A binding
		reads one of them only when the catch body reads the variable, so
		an unread catch-all arm and an unread `catch (e:String)` assign nothing.
		Reading the carried value reads the raised object once.
	**/
	static function valueReads(dispatched:Array<{v:TVar, expr:TypedExpr}>):{exception:Int, thrown:Int, thrownTests:Int} {
		var exception = 0;
		var thrown = 0;
		var thrownTests = 0;
		for (current in dispatched) {
			var subclass = isHaxeExceptionSubclassType(current.v.t);
			var exact = isExactHaxeExceptionType(current.v.t);
			var anything = exact || isDynamicType(current.v.t);
			if (subclass) {
				exception++;
			} else if (!anything) {
				thrown++;
				thrownTests++;
			}
			if (isRead(current)) {
				if (subclass || exact) {
					exception++;
				} else {
					thrown++;
				}
			}
			if (anything) {
				break;
			}
		}
		return {exception: exception + (thrown > 0 ? 1 : 0), thrown: thrown, thrownTests: thrownTests};
	}

	/** True when the catch body reads its variable, in a nested function too. **/
	static function isRead(current:{v:TVar, expr:TypedExpr}):Bool {
		var found = false;
		function visit(expr:TypedExpr):Void {
			if (found) {
				return;
			}
			switch (expr.expr) {
				case TLocal(read) if (read.id == current.v.id):
					found = true;
				case _:
					TypedExprTools.iter(expr, visit);
			}
		}
		visit(current.expr);
		return found;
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
			cursor = cursor.superClass == null ? null : RubyTypeSnapshots.classOf(cursor.superClass.t);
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
		var body:Array<RubyStatement> = isRead(current) ? [RubyAssign(RubyLocal(localName(current.v)), bindingValue)] : [];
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

	/**
		Resolves the Ruby constant a catch arm tests, or reports the arm. A type
		without a Ruby constant is reported at the body of the arm, because the
		typed tree keeps no position for the catch variable.
	**/
	static function catchTypeName(current:{v:TVar, expr:TypedExpr}, rubyTypeName:Type->Null<String>):String {
		RubyErasedTypeUses.requireCaught(current.v.t, current.expr.pos);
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
			case TNew(classRef, _, _): isHaxeExceptionClass(RubyTypeSnapshots.classOf(classRef));
			case _: false;
		}
	}

	static function runtimeCall(helper:RubyRuntimeHelper, args:Array<RubyExpr>):RubyExpr {
		return RubyRuntimeCall(RubyRuntimePlan.select(helper), args);
	}

	static function isDynamicType(type:Type):Bool {
		return RubyDynamicValueSemantics.isDynamicType(type);
	}

	static function isExactHaxeExceptionType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _): isStdExceptionClass(RubyTypeSnapshots.classOf(classRef));
			case _: false;
		}
	}

	static function isHaxeExceptionType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _): isHaxeExceptionClass(RubyTypeSnapshots.classOf(classRef));
			case _: false;
		}
	}

	static function isHaxeExceptionSubclassType(type:Type):Bool {
		return isHaxeExceptionType(type) && !isExactHaxeExceptionType(type);
	}
}
#end
