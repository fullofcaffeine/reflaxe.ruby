package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Expr.Binop;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyRuntimePlan;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;

/** How the caller of `RubyArithmeticLowering.binary` reads operands and records runtime use. **/
typedef RubyArithmeticHost = {
	/** The Ruby of an operand. **/
	var compile:TypedExpr->RubyExpr;

	/** True under the `portable` profile. **/
	var isPortable:() -> Bool;

	/** Marks the core runtime as used by a helper call. **/
	var markCoreRuntimeUse:() -> Void;
}

/**
	Selects the Ruby of a Haxe arithmetic, order, bit, or shift operator whose value
	differs from the Ruby operator of the same spelling.

	Ordinary code (`RubyCompiler.compileBinaryOp`) and the expressions of a view
	(`rails.RailsTemplateArithmetic`) both ask this service, so an operator
	cannot have one value in a class and another value in a template
	(haxe_ruby-5ef1.59). The rules are those of docs/profiles.md, "Int
	Arithmetic".

	The service also owns the type rule for `haxe.Int32`: which results need the
	signed 32-bit wrap, and which typed producers already have it.
**/
class RubyArithmeticLowering {
	/**
		The lowering of `lhs op rhs`, or null when the plain Ruby operator gives
		the value of ordinary code. String `+` and equality are not here:
		the caller handles them first.
	**/
	public static function binary(op:Binop, lhs:TypedExpr, rhs:TypedExpr, resultType:Null<Type>, host:RubyArithmeticHost):Null<RubyExpr> {
		var helper = (name:RubyRuntimeHelper) -> {
			host.markCoreRuntimeUse();
			return RubyRuntimeCall(RubyRuntimePlan.select(name), [host.compile(lhs), host.compile(rhs)]);
		};
		return switch (op) {
			case OpDiv: helper(RubyRuntimeHelper.MathDivide);
			case OpMod if (host.isPortable()):
				host.markCoreRuntimeUse();
				RubyNumericLowering.remainder(host.compile(lhs), host.compile(rhs));
			case OpAdd if (RubyDynamicValueSemantics.isDynamicOperand(lhs)
				|| RubyDynamicValueSemantics.isDynamicOperand(rhs)): helper(RubyRuntimeHelper.DynamicAdd);
			case OpGt | OpGte | OpLt | OpLte:
				var comparison = comparisonHelper(lhs, rhs);
				comparison == null ? null : RubyBinary(RubyOperators.binopToRuby(op), helper(comparison), RubyInt("0"));
			// Haxe Int shifts use the low five count bits and a signed 32-bit left
			// operand. Ruby accepts arbitrary counts and grows Integer precision, so
			// direct `<<`/`>>` would silently diverge for counts such as 32 or 33.
			case OpShl: RubyInt32Lowering.shiftLeft(host.compile(lhs), host.compile(rhs));
			case OpShr: RubyInt32Lowering.shiftRight(host.compile(lhs), host.compile(rhs));
			case OpUShr: RubyInt32Lowering.shiftRightUnsigned(host.compile(lhs), host.compile(rhs));
			case _ if (isInt32(resultType)): RubyInt32Lowering.clamp(RubyBinary(RubyOperators.binopToRuby(op), host.compile(lhs), host.compile(rhs)));
			case _: null;
		}
	}

	/**
		The helper that orders two values for `<`, `<=`, `>`, and `>=`, or null for
		the Ruby operator. Two numbers use the operator. Two Strings need Haxe's
		answer for null, and an untyped operand can hold a value that Ruby
		cannot order (docs/profiles.md, "Dynamic Comparison").
	**/
	static function comparisonHelper(lhs:TypedExpr, rhs:TypedExpr):Null<RubyRuntimeHelper> {
		if (RubyDynamicValueSemantics.isDynamicOperand(lhs) || RubyDynamicValueSemantics.isDynamicOperand(rhs)) {
			return RubyRuntimeHelper.DynamicCompare;
		}
		return RubyStringConcatSemantics.isStringType(lhs.t)
			&& RubyStringConcatSemantics.isStringType(rhs.t) ? RubyRuntimeHelper.StringCompare : null;
	}

	/** Wraps `value` when `type`, the type of the place that receives it, is `haxe.Int32`. **/
	public static function clamped(type:Null<Type>, value:RubyExpr):RubyExpr {
		return isInt32(type) ? RubyInt32Lowering.clamp(value) : value;
	}

	/**
		The value that an unchecked cast to `haxe.Int32` must wrap, or null when
		`expr` is no such cast or its value has the range already. Parentheses,
		metadata, and other unchecked casts around the cast are looked through.
	**/
	public static function int32CastValue(expr:TypedExpr):Null<TypedExpr> {
		return switch (expr.expr) {
			case TCast(inner, null) if (isInt32(expr.t)): isNormalizedInt32(inner) ? null : inner;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): int32CastValue(inner);
			case _: null;
		}
	}

	public static function isInt32(type:Null<Type>):Bool {
		return type != null && TypeTools.toString(type) == "haxe.Int32";
	}

	/**
		Report whether a typed producer has already enforced the `haxe.Int32` range.

		Int32 casts are result boundaries in Haxe, but blindly wrapping every nested
		boundary would emit repeated centered-modulo expressions around increments,
		assignments, and compiler-generated result blocks. Those producers already
		normalize from their Int32 type contract, so walking through transparent AST
		wrappers keeps the generated Ruby readable without weakening the range check.
	**/
	public static function isNormalizedInt32(expr:TypedExpr):Bool {
		if (isInt32(expr.t)) {
			return true;
		}
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
				isNormalizedInt32(inner);
			case TUnop((OpIncrement | OpDecrement), _, inner):
				isInt32(inner.t);
			case TBinop(OpAssign, lhs, _):
				isInt32(lhs.t);
			case TBlock(expressions) if (expressions.length > 0):
				var last = expressions[expressions.length - 1];
				switch (last.expr) {
					case TLocal(returned):
						var normalized = false;
						for (candidate in expressions) {
							switch (candidate.expr) {
								case TVar(variable, init) if (variable.id == returned.id && init != null):
									normalized = isNormalizedInt32(init);
								case _:
							}
						}
						normalized;
					case _:
						isNormalizedInt32(last);
				}
			case _:
				false;
		}
	}
}
#end
