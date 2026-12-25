package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.TVar;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.ast.RubyAST;

/**
	Owns the control-flow analysis behind Ruby block lowering.

	Haxe exposes one ordinary typed function parameter. The compiler uses this
	analysis to choose Ruby's implementation detail: direct required callbacks
	can become `yield`, while values that escape their immediate method must be
	captured as `&block`. It also protects Haxe callback-local `return` semantics
	when an inline function is attached to a native Ruby call.
**/
class RubyBlockSemantics {
	/**
		The value after `&` for the stored function `callback`. A lambda checks its
		arguments, so it cannot take the values that Ruby yields to a block that
		ignores them, as `Rails.cache.fetch` does with the key and the options.
	**/
	public static function passed(callback:RubyExpr, yieldsMore:Bool):RubyExpr {
		return yieldsMore ? RubyCallableLambda([RubyRestParameter("_yielded")], [RubyExprStatement(RubyCall(callback, "call", []))]) : callback;
	}

	/**
		Returns whether a block parameter is used as a first-class value.

		Only a direct call in the declaring method is non-escaping. Assignment,
		return, storage, positional/keyword passing, forwarding, field access, or
		use from a nested function requires a captured Ruby block. The analysis is
		intentionally conservative: an unfamiliar shape captures instead of
		risking a `yield` that changes observable behavior.
	**/
	public static function parameterEscapes(body:TypedExpr, parameter:TVar):Bool {
		var escapes = false;

		function scan(expr:TypedExpr, nestedFunctionDepth:Int):Void {
			if (escapes) {
				return;
			}
			switch (expr.expr) {
				case TCall(callee, args) if (nestedFunctionDepth == 0 && isDirectParameterCall(callee, parameter.id)):
					// The callee occurrence is consumed by `yield`; arguments can still
					// contain an escaping reference and therefore must be inspected.
					for (arg in args) {
						scan(arg, nestedFunctionDepth);
					}
				case TFunction(fn):
					// A direct-looking call inside a closure still captures the outer
					// parameter and cannot use the declaring method's implicit block.
					scan(fn.expr, nestedFunctionDepth + 1);
				case TLocal(variable) if (variable.id == parameter.id):
					escapes = true;
				case _:
					TypedExprTools.iter(expr, child -> scan(child, nestedFunctionDepth));
			}
		}

		scan(body, 0);
		return escapes;
	}

	/**
		Names the locals of one loop pass that a nested function captures.

		A Haxe loop body is a scope: a local declared in it (the `for` variable
		included, which Haxe declares at the top of the body) is a new variable in
		every pass. A Ruby `while` has no scope, so closures made in different
		passes would share one variable and all see its last value. The result
		tells loop lowering to use a block, where such a local is per-pass, and is
		`null` when no closure captures a pass local, so ordinary loops keep the
		plain `while`.

		Locals of a nested loop belong to that loop's own analysis, and locals of a
		nested function are already per-call. The analysis does not try to prove
		that a closure stays inside its pass: a capture always selects the block.
	**/
	public static function loopPassCaptures(body:TypedExpr, loopVariable:Null<TVar>, localName:TVar->String):Null<Array<String>> {
		var declared = new Map<Int, TVar>();
		if (loopVariable != null) {
			declared.set(loopVariable.id, loopVariable);
		}
		function collect(expr:TypedExpr):Void {
			switch (expr.expr) {
				case TFunction(_) | TWhile(_, _, _) | TFor(_, _, _):
					return;
				case TVar(variable, _):
					declared.set(variable.id, variable);
				case TTry(_, catches):
					for (handler in catches) {
						declared.set(handler.v.id, handler.v);
					}
				case _:
			}
			TypedExprTools.iter(expr, collect);
		}
		collect(body);

		var captured = new Array<String>();
		var seen = new Map<Int, Bool>();
		function scan(expr:TypedExpr, inFunction:Bool):Void {
			switch (expr.expr) {
				case TFunction(fn):
					scan(fn.expr, true);
				case TLocal(variable) if (inFunction && declared.exists(variable.id) && !seen.exists(variable.id)):
					seen.set(variable.id, true);
					captured.push(localName(variable));
				case _:
					TypedExprTools.iter(expr, child -> scan(child, inFunction));
			}
		}
		scan(body, false);
		return captured.length == 0 ? null : captured;
	}

	/** True when `callee` is the named function variable, ignoring transparent wrappers. **/
	public static function isDirectParameterCall(callee:TypedExpr, parameterId:Int):Bool {
		return switch (callee.expr) {
			case TLocal(variable): variable.id == parameterId;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): isDirectParameterCall(inner, parameterId);
			case _: false;
		}
	}

	/**
		Returns whether an inline Haxe callback needs strict lambda semantics.

		Ruby `return` inside an ordinary block exits the enclosing method. A Haxe
		`return` exits only its function, so every non-tail return forces a lambda
		that is passed with `&`. A single final return is safe to rewrite as the
		native block's result. Returns inside nested functions belong to those
		functions and do not affect the outer callback's choice.
	**/
	public static function inlineFunctionNeedsLambda(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TFunction(fn): hasUnsafeReturn(fn.expr, true);
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): inlineFunctionNeedsLambda(inner);
			case _: true;
		}
	}

	static function hasUnsafeReturn(expr:TypedExpr, tailPosition:Bool):Bool {
		return switch (expr.expr) {
			case TReturn(value): !tailPosition || (value != null && hasUnsafeReturn(value, false));
			case TBlock(expressions):
				var unsafe = false;
				for (index => child in expressions) {
					if (hasUnsafeReturn(child, tailPosition && index == expressions.length - 1)) {
						unsafe = true;
						break;
					}
				}
				unsafe;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
				hasUnsafeReturn(inner, tailPosition);
			case TFunction(_):
				false;
			case _:
				var unsafe = false;
				TypedExprTools.iter(expr, child -> {
					if (!unsafe && hasUnsafeReturn(child, false)) {
						unsafe = true;
					}
				});
				unsafe;
		}
	}
}
#end
