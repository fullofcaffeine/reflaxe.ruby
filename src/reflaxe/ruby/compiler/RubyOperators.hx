package reflaxe.ruby.compiler;

import haxe.macro.Expr.Binop;
import haxe.macro.Expr.Unop;

/**
	The Ruby spelling of a Haxe operator.

	This table only spells an operator. A lowering whose Haxe meaning differs
	from the Ruby operator of the same spelling chooses its own shape before it
	reaches this table: division, portable `%`, shifts, and `haxe.Int32` results
	go through `RubyArithmeticLowering`, equality through `RubyEqualityLowering`,
	and `++`/`--` through `RubyPlaceLowering`. The template printer uses the
	same spelling for ERB expressions.
**/
class RubyOperators {
	public static function binopToRuby(op:Binop):String {
		return switch (op) {
			case OpAdd: "+";
			case OpSub: "-";
			case OpMult: "*";
			case OpDiv: "/";
			case OpMod: "%";
			case OpEq: "==";
			case OpNotEq: "!=";
			case OpGt: ">";
			case OpGte: ">=";
			case OpLt: "<";
			case OpLte: "<=";
			case OpBoolAnd: "&&";
			case OpBoolOr: "||";
			case OpAnd: "&";
			case OpOr: "|";
			case OpXor: "^";
			case OpShl: "<<";
			case OpShr | OpUShr: ">>";
			case OpAssign: "=";
			case OpAssignOp(inner): binopToRuby(inner);
			case _: "+";
		}
	}

	/** `++` and `--` spell as nothing here; their lowering is a place update. **/
	public static function unopToRuby(op:Unop):String {
		return switch (op) {
			case OpNot: "!";
			case OpNeg: "-";
			case OpNegBits: "~";
			case OpIncrement | OpDecrement: "";
			case _: "";
		}
	}
}
