package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyASTPrinter;
import reflaxe.ruby.ast.RubyPrecedence;

/**
	The Ruby text of one template expression, with the level of its outermost
	operator.

	A view hides or shows content by the value of a condition, so text that Ruby
	reads differently from the Haxe tree can show content to the wrong user:
	`!(a || b)` is not `!a || b` (haxe_ruby-5ef1.58). The text is therefore
	private. A caller that writes something next to it must use one of the
	constructors below, and each of them adds the parentheses that Ruby needs at
	that place. `argument` gives the text for a place that is delimited on both
	sides: an ERB tag, a call argument, an array element.

	`RubyCompiler.templateCode` returns this type, so a new expression form
	cannot return plain text without a statement about its level (`primary`,
	`text`).

	Parentheses appear only where Ruby would read another tree and the value could
	differ (`binary` lists the operands that need none). The source
	parentheses (`TParenthesis`) are not read, because macros, inlining, and
	view-local helpers build trees that have none.
**/
class RailsTemplateCode {
	final code:String;
	final level:RubyLevel;

	/** The operator of a chain that has no other operator of its level, such as `a * b * c`. **/
	final chain:Null<String>;

	/** The node that the text was printed from, when the ordinary lowering made it. **/
	final printed:Null<RubyExpr>;

	function new(code:String, level:RubyLevel, ?chain:String, ?printed:RubyExpr) {
		this.code = code;
		this.level = level;
		this.chain = chain;
		this.printed = printed;
	}

	/** A name, a literal, a call with parentheses, or text in brackets. **/
	public static function primary(code:String):RailsTemplateCode {
		return new RailsTemplateCode(code, Primary);
	}

	/** Ruby text from another owner. Its level is read from the text. **/
	public static function text(code:String):RailsTemplateCode {
		return new RailsTemplateCode(code, RubyPrecedence.ofText(code));
	}

	/**
		An expression of the ordinary lowering. Ruby gives a `do ... end` block to
		the first call of an ERB tag (`truncate names.map do ... end`), so a call
		with such a block gets parentheses in every place.
	**/
	public static function ruby(expr:RubyExpr):RailsTemplateCode {
		var code = RubyASTPrinter.printEmbeddedExpr(expr);
		var isOpenBlock = endsWithOpenBlock(expr) && code.indexOf("\n") != -1;
		return new RailsTemplateCode(isOpenBlock ? "(" + code + ")" : code, expr.match(RubyRawExpr(_)) ? RubyPrecedence.ofText(code) : Primary, null, expr);
	}

	static function endsWithOpenBlock(expr:RubyExpr):Bool {
		return switch (expr) {
			case RubyCallableCall(receiver, _, _, block): block != null || (receiver != null && endsWithOpenBlock(receiver));
			case RubyCall(receiver, _, _) if (receiver != null): endsWithOpenBlock(receiver);
			case RubyMember(receiver, _) | RubyIndex(receiver, _): endsWithOpenBlock(receiver);
			case _: false;
		}
	}

	/**
		`lhs op rhs`. `integers` is true when both operands are Haxe Ints.

		Some operands have the same value without parentheses: `a && (b && c)`,
		and on Ints `a + (b - c)` or `a * (b * c)`. They get none, so the ERB of a
		view that was right does not change.
	**/
	public static function binary(op:String, lhs:RailsTemplateCode, rhs:RailsTemplateCode, integers:Bool):RailsTemplateCode {
		var level = RubyPrecedence.binary(op);
		var sameValue = switch (op) {
			case "&&" | "||": rhs.chain == op;
			case "+": integers && rhs.level == level;
			case "*" | "&" | "|" | "^": integers && rhs.chain == op;
			case _: false;
		}
		var isChain = (level < lhs.level || lhs.chain == op) && (level < rhs.level || rhs.chain == op);
		return new RailsTemplateCode(lhs.operand(RubyPrecedence.leftOperand(op))
			+ " "
			+ op
			+ " "
			+ (sameValue ? rhs.code : rhs.operand(RubyPrecedence.rightOperand(op))), level,
			isChain ? op : null);
	}

	/** `op value`, for `!`, `-`, and `~`. The sign of a product can be taken from its first factor: `-a * b`. **/
	public static function unary(op:String, value:RailsTemplateCode):RailsTemplateCode {
		return if (op == "") {
			value;
		} else if (op == "-" && value.chain == "*" && !~/^[0-9]+\.[a-z]/.match(value.code)) {
			new RailsTemplateCode(op + value.code, value.level, value.chain);
		} else {
			new RailsTemplateCode(RubyPrecedence.prefix(op, value.code, value.level), RubyPrecedence.ofPrefix(op, value.code));
		}
	}

	/** `(cond ? then : else)`. **/
	public static function conditional(cond:RailsTemplateCode, thenCode:RailsTemplateCode, elseCode:RailsTemplateCode):RailsTemplateCode {
		return primary("(" + cond.operand(LogicalOr) + " ? " + thenCode.operand(LogicalOr) + " : " + elseCode.operand(LogicalOr) + ")");
	}

	/** The value as the receiver of `suffix`: `.name`, `.call(...)`, or `[...]`. **/
	public function followedBy(suffix:String):RailsTemplateCode {
		return primary(operand(Primary) + suffix);
	}

	/** The value as a node of the ordinary lowering, for `RubyASTPrinter`. **/
	public function node():RubyExpr {
		return printed ?? RubyRawExpr(code);
	}

	/** The text for a place that is delimited on both sides. **/
	public function argument():String {
		return code;
	}

	function operand(required:RubyLevel):String {
		return RubyPrecedence.group(code, level, required);
	}
}
#end
