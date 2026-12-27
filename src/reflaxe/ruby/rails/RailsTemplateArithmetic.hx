package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Binop;
import haxe.macro.Expr.Unop;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyRuntimePlan;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;
import reflaxe.ruby.compiler.RubyArithmeticLowering;
import reflaxe.ruby.compiler.RubyEqualityLowering;
import reflaxe.ruby.compiler.RubyInt32Lowering;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;
import reflaxe.ruby.compiler.RubyOperators.binopToRuby;
import reflaxe.ruby.compiler.RubyOperators.unopToRuby;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.rails.RailsTemplateCode.RailsTemplateNumber;

/**
	The operators of a view expression.

	The value comes from the lowering of ordinary code
	(`RubyArithmeticLowering`): 1.x views printed the Ruby operator, so `7 / 2`
	was `3` (haxe_ruby-5ef1.59). This module adds the two things that only a view
	needs.

	**The text of a quotient.** `/` now gives a Ruby Float, whose Ruby text for
	`10 / 2` is `5.0`, where 1.x printed `5`. `RailsTemplateNumber` follows each
	Float that was an Integer in 1.x through arithmetic, ternaries, and view-local
	helpers. Where such a value becomes text, `HXRuby.stringify` gives its Haxe
	text, `5` or `3.5`. A Float that was a Float in 1.x keeps its Ruby text.

	**Plain ERB.** A division that has a Ruby Float operand is right with the Ruby
	operator and keeps it, and so does a quotient whose fraction cannot change the
	result (`dropsFraction`). Haxe lets an Int into a local, a field, or a result
	of type `Float`, and Ruby keeps the Integer. So a division of such a value is
	a Float division in Ruby: `price / 2` is `price / 2.0`, and `price / rate` is
	`price.fdiv(rate)`.
**/
class RailsTemplateArithmetic {
	/** `lhs op rhs` for every operator except String `+`. `host` gives `RubyArithmeticLowering` its operands. **/
	public static function binary(op:Binop, expr:TypedExpr, lhs:TypedExpr, rhs:TypedExpr, print:TypedExpr->RailsTemplateCode,
			host:(compile:TypedExpr->RubyExpr)->RubyArithmeticHost):RailsTemplateCode {
		if (op == OpEq || op == OpNotEq) {
			return equality(op == OpNotEq, lhs, rhs, print, host);
		}
		var left = dropsFraction(op, lhs, rhs) ? plainQuotient(lhs, print) : print(lhs);
		var right = dropsFraction(mirrored(op), rhs, lhs) ? plainQuotient(rhs, print) : print(rhs);
		var numbers = [numberOf(lhs, left), numberOf(rhs, right)];
		if (op == OpDiv && (numbers.contains(RubyFloat) || numbers.contains(DeclaredFloat))) {
			var hasFloat = numbers.contains(RubyFloat) || numbers.contains(ExactFloat);
			var quotient = hasFloat ? RailsTemplateCode.binary("/", left, right, false) : RailsTemplateCode.floatQuotient(left, right);
			return quotient.numbered(RubyFloat);
		}
		var plain = RailsTemplateCode.binary(binopToRuby(op), left, right, isInt(lhs.t) && isInt(rhs.t));
		if (isPlainShift(op, lhs, rhs) || (RubyArithmeticLowering.isInt32(expr.t) && keepsInt32Range(expr))) {
			return plain;
		}
		var lowered = RubyArithmeticLowering.binary(op, lhs, rhs, expr.t,
			host(operand -> RailsTemplateExpressionLowering.printedOperand(operand, operand == lhs ? left : right)));
		var code = lowered == null ? plain : RailsTemplateCode.ruby(lowered);
		return switch (op) {
			case OpDiv: withNumber(code, ExactFloat);
			case OpAdd | OpSub | OpMult | OpMod: withNumber(code, numberOfResult(numbers));
			case _: code;
		}
	}

	/**
		`lhs == rhs`, or `lhs != rhs` with `negate`, with the comparison of
		ordinary code: Haxe compares arrays and enum values with arguments by
		identity, and Ruby `==` compares their contents.

		A structure differs in one point. A view gets Rails models through
		structure types, and two copies of one record are equal by primary key.
		`HXRuby.dynamic_equal?` keeps that and compares an object literal by
		identity.
	**/
	static function equality(negate:Bool, lhs:TypedExpr, rhs:TypedExpr, print:TypedExpr->RailsTemplateCode,
			host:(compile:TypedExpr->RubyExpr)->RubyArithmeticHost):RailsTemplateCode {
		var kind = RubyEqualityLowering.kindOf(lhs, rhs);
		if (kind == RubyEquals) {
			return RailsTemplateCode.binary(negate ? "!=" : "==", print(lhs), print(rhs), false);
		}
		var operands = host(operand -> RailsTemplateExpressionLowering.printedOperand(operand, print(operand)));
		if (kind == Identity && (RubyEqualityLowering.isStructure(lhs.t) || RubyEqualityLowering.isStructure(rhs.t))) {
			kind = Runtime;
		}
		return RailsTemplateCode.ruby(RubyEqualityLowering.compareAs(kind, negate, operands.compile(lhs), operands.compile(rhs), operands.markCoreRuntimeUse));
	}

	/** `!value`, `-value`, or `~value`. **/
	public static function unary(op:Unop, value:TypedExpr, code:RailsTemplateCode):RailsTemplateCode {
		return withNumber(RailsTemplateCode.unary(unopToRuby(op), code), numberOf(value, code));
	}

	/** `cond ? whenTrue : whenFalse`. Each branch keeps its own text. **/
	public static function conditional(cond:RailsTemplateCode, whenTrue:TypedExpr, whenFalse:TypedExpr, print:TypedExpr->RailsTemplateCode):RailsTemplateCode {
		var thenCode = print(whenTrue);
		var elseCode = print(whenFalse);
		return RailsTemplateCode.conditional(cond, thenCode, elseCode).numbered(oneOf([numberOf(whenTrue, thenCode), numberOf(whenFalse, elseCode)]));
	}

	/** The arguments of a static call. `Math.floor` drops the fraction of a quotient itself. **/
	public static function callArguments(owner:ClassType, field:ClassField, params:Array<TypedExpr>,
			print:TypedExpr->RailsTemplateCode):Array<RailsTemplateCode> {
		var floors = isMath(owner) && (field.name == "floor" || field.name == "ffloor");
		return [
			for (param in params)
				floors && isIntQuotient(param) ? plainQuotient(param, print) : print(param)
		];
	}

	/** The result `code` of a static call. `Math.abs`, `min`, and `max` give one of their arguments, so an Integer stays one. **/
	public static function callResult(owner:ClassType, field:ClassField, params:Array<TypedExpr>, args:Array<RailsTemplateCode>,
			code:RailsTemplateCode):RailsTemplateCode {
		if (!isMath(owner) || ["abs", "min", "max"].indexOf(field.name) == -1) {
			return code;
		}
		var number = oneOf([for (index in 0...params.length) numberOf(params[index], args[index])]);
		return withNumber(code, number);
	}

	/** `code` for a cast of `value` to `haxe.Int32`: the value in the signed 32-bit range. **/
	public static function int32(value:TypedExpr, code:RailsTemplateCode):RailsTemplateCode {
		return keepsInt32Range(value) ? code : RailsTemplateCode.ruby(RubyInt32Lowering.clamp(RailsTemplateExpressionLowering.printedOperand(value, code)));
	}

	/** `code`, the Ruby of `expr`, with its number. An argument or the body of a view-local helper keeps it where it is used. **/
	public static function resolved(expr:TypedExpr, code:RailsTemplateCode):RailsTemplateCode {
		return code.number == null ? code.numbered(numberOf(expr, code)) : code;
	}

	/** The number of a sum, a difference, a product, or a remainder. One Ruby Float makes the result one. **/
	static function numberOfResult(numbers:Array<RailsTemplateNumber>):RailsTemplateNumber {
		return if (numbers.contains(RubyFloat)) {
			RubyFloat;
		} else if (numbers.contains(DeclaredFloat)) {
			numbers.contains(ExactFloat) ? RubyFloat : DeclaredFloat;
		} else {
			numbers.contains(ExactFloat) ? ExactFloat : NotFloat;
		}
	}

	/** The number of a value that is one of several values. It is a Float only when every one of them is. **/
	static function oneOf(numbers:Array<RailsTemplateNumber>):RailsTemplateNumber {
		return if (!numbers.contains(RubyFloat) && !numbers.contains(DeclaredFloat)) {
			numbers.contains(ExactFloat) ? ExactFloat : NotFloat;
		} else {
			numbers.contains(NotFloat) ? NotFloat : numbers.contains(DeclaredFloat) ? DeclaredFloat : RubyFloat;
		}
	}

	static function numberOf(expr:TypedExpr, code:RailsTemplateCode):RailsTemplateNumber {
		return code.number ?? (!isCoreAbstract(Context.followWithAbstracts(unwrap(expr).t),
			"Float") ? NotFloat : isRubyFloat(expr) ? RubyFloat : DeclaredFloat);
	}

	/**
		True for a value of type `Float` that is a Ruby Float for certain: a literal,
		a function of `Math` that always gives one, or a column of a model, which
		Rails reads as a Float or a BigDecimal.
	**/
	static function isRubyFloat(expr:TypedExpr):Bool {
		return switch (unwrap(expr).expr) {
			case TConst(TFloat(_)): true;
			case TField(_, FStatic(RubyTypeSnapshots.classOf(_) => owner, _.get().name => "PI")) if (isMath(owner)): true;
			case TField(_, FInstance(_, _, _.get().meta => meta)): meta.has(":railsColumn");
			case TCall({expr: TField(_, FStatic(RubyTypeSnapshots.classOf(_) => owner, _.get().name => name))},
				_): isMath(owner) && !["abs", "min", "max"].contains(name);
			case _: false;
		}
	}

	/** An `ExactFloat` prints its Haxe text. `HXRuby` is loaded: the division that made it marked the runtime. **/
	static function withNumber(code:RailsTemplateCode, number:RailsTemplateNumber):RailsTemplateCode {
		return code.numbered(number,
			number == ExactFloat ? RailsTemplateCode.ruby(RubyRuntimeCall(RubyRuntimePlan.select(RubyRuntimeHelper.Stringify), [code.node()])) : null);
	}

	/**
		True when `quotient op other` has the same result with and without the
		fraction of `quotient`, for every operand that the types allow: `a / 2 >= n`
		and `a / 2 < n` with Ints. The divisor is a literal, because Ruby raises
		for an Integer division by zero and Haxe does not.
	**/
	static function dropsFraction(op:Null<Binop>, quotient:TypedExpr, other:TypedExpr):Bool {
		return (op == OpGte || op == OpLt) && isIntQuotient(quotient) && isPlainInt(other.t) && switch (unwrap(quotient).expr) {
			case TBinop(_, _, divisor): unwrap(divisor).expr.match(TConst(TInt(_ != 0 => true)));
			case _: false;
		}}

	/** `x % y`, `x & y`, `x | y`, `x ^ y`, and `~x` on `haxe.Int32` operands: Ruby gives a result in the signed 32-bit range. **/
	static function keepsInt32Range(value:TypedExpr):Bool {
		return switch (unwrap(value).expr) {
			case TBinop(OpMod | OpAnd | OpOr | OpXor, lhs, rhs): isInInt32Range(lhs) && isInInt32Range(rhs);
			case TUnop(OpNegBits, _, inner): isInInt32Range(inner);
			case _: false;
		}
	}

	/** `x >> 2` for a `haxe.Int32` and a literal count that needs no mask. **/
	static function isPlainShift(op:Binop, lhs:TypedExpr, rhs:TypedExpr):Bool {
		return op == OpShr && isInInt32Range(lhs) && switch (unwrap(rhs).expr) {
			case TConst(TInt(count)): count >= 0 && count < 32;
			case _: false;
		}}

	static function isInInt32Range(expr:TypedExpr):Bool {
		return RubyArithmeticLowering.isNormalizedInt32(expr) || unwrap(expr).expr.match(TConst(TInt(_)));
	}

	static function mirrored(op:Binop):Null<Binop> {
		return switch (op) {
			case OpLte: OpGte;
			case OpGt: OpLt;
			case _: null;
		}
	}

	static function isIntQuotient(expr:TypedExpr):Bool {
		return switch (unwrap(expr).expr) {
			case TBinop(OpDiv, lhs, rhs): isPlainInt(lhs.t) && isPlainInt(rhs.t);
			case _: false;
		}
	}

	/** The quotient of two Ints with the Ruby operator, which rounds down. **/
	static function plainQuotient(expr:TypedExpr, print:TypedExpr->RailsTemplateCode):RailsTemplateCode {
		return switch (unwrap(expr).expr) {
			case TBinop(OpDiv, lhs, rhs): RailsTemplateCode.binary("/", print(lhs), print(rhs), true).numbered(NotFloat);
			case _: print(expr);
		}
	}

	static function isMath(owner:ClassType):Bool {
		return owner.pack.length == 0 && owner.name == "Math";
	}

	/** An `Int`, also behind an abstract over it, and not `Null<Int>`: a null operand makes Ruby raise. **/
	static function isPlainInt(type:Type):Bool {
		return isInt(type) && !isCoreAbstract(TypeTools.follow(type), "Null");
	}

	static function isInt(type:Type):Bool {
		return isCoreAbstract(Context.followWithAbstracts(type), "Int");
	}

	static function isCoreAbstract(type:Type, name:String):Bool {
		return switch (type) {
			case TAbstract(ref, _): ref.toString() == name;
			case _: false;
		}
	}
}
#end
