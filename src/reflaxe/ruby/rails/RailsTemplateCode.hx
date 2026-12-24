package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyASTPrinter;
import reflaxe.ruby.ast.RubyPrecedence;

/**
	The Ruby number that a template expression gives. The static type `Float`
	does not tell: Haxe lets an Int into a Float, and Ruby keeps the Integer
	(`Math.max(used, 1)` is an Integer when `used` is one).
**/
enum RailsTemplateNumber {
	/** An Integer, a value that can be an Integer, or no number. Ruby `/` on two of these drops the fraction. **/
	NotFloat;

	/**
		A value of the Haxe type `Float` that nothing proves to be a Ruby Float: a
		local, a field, or the result of a function. Haxe lets an Int into it, so it
		can hold an Integer.
	**/
	DeclaredFloat;

	/** A Ruby Float, also in 1.x. An ERB tag prints its Ruby text (`5.0`; docs/profiles.md, "Text Of Values"). **/
	RubyFloat;

	/** A Ruby Float where 1.x gave an Integer. An ERB tag prints its Haxe text, which is `5` as in 1.x, and not `5.0`. **/
	ExactFloat;
}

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

	/** The number of the value, or null when only the static type is known (`RailsTemplateArithmetic.numberOf`). **/
	public final number:Null<RailsTemplateNumber>;

	/** What an ERB tag prints for the value, when that is not the value itself. **/
	final shown:Null<RailsTemplateCode>;

	function new(code:String, level:RubyLevel, ?chain:String, ?printed:RubyExpr, ?number:RailsTemplateNumber, ?shown:RailsTemplateCode) {
		this.code = code;
		this.level = level;
		this.chain = chain;
		this.printed = printed;
		this.number = number;
		this.shown = shown;
	}

	/** The same code with a known number, and with `shown` as the text for an ERB tag. **/
	public function numbered(number:RailsTemplateNumber, ?shown:RailsTemplateCode):RailsTemplateCode {
		return new RailsTemplateCode(code, level, chain, printed, number, shown ?? this.shown);
	}

	/** The code in parentheses, as an inlined view-local helper and its arguments are printed. **/
	public function inParentheses():RailsTemplateCode {
		return new RailsTemplateCode("(" + code + ")", Primary, null, null, number, shown == null ? null : shown.inParentheses());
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
		var value = primary("(" + cond.operand(LogicalOr) + " ? " + thenCode.operand(LogicalOr) + " : " + elseCode.operand(LogicalOr) + ")");
		return if (thenCode.shown == null && elseCode.shown == null) {
			value;
		} else {
			new RailsTemplateCode(value.code, value.level, null, null, null, conditional(cond, thenCode.shown ?? thenCode, elseCode.shown ?? elseCode));
		}
	}

	/** `left / right` as a Float division for operands that can be Integers: `price / 2.0`, or `price.fdiv(rate)`. **/
	public static function floatQuotient(left:RailsTemplateCode, right:RailsTemplateCode):RailsTemplateCode {
		return ~/^[0-9]+$/.match(right.code) ? binary("/", left, primary(right.code + ".0"), false) : left.followedBy(".fdiv(" + right.argument() + ")");
	}

	/** The value as the receiver of `suffix`: `.name`, `.call(...)`, or `[...]`. **/
	public function followedBy(suffix:String):RailsTemplateCode {
		return primary(operand(Primary) + suffix);
	}

	/** The value as a node of the ordinary lowering, for `RubyASTPrinter`. **/
	public function node():RubyExpr {
		return printed ?? RubyRawExpr(code);
	}

	/** The value as text for a place that is delimited on both sides: a call argument, an index, a partial local. **/
	public function argument():String {
		return code;
	}

	/** The text for an ERB tag, an interpolation, or an argument that a Rails helper prints. **/
	public function output():String {
		return shown == null ? code : shown.code;
	}

	/** `Std.string(value)`, as the text that an ERB tag prints for the value. **/
	public function toText():RailsTemplateCode {
		var text = shown ?? this;
		// A `shown` node is the `HXRuby.stringify` call, which gives a String.
		return shown?.printed != null ? text : text.followedBy(".to_s");
	}

	function operand(required:RubyLevel):String {
		return RubyPrecedence.group(code, level, required);
	}
}
#end
