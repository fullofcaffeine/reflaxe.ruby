package reflaxe.ruby.ast;

/**
	How tightly the outermost operator of a Ruby expression binds, from loose to
	tight. The order is the operator table of Ruby, not of Haxe: in Ruby every
	bit operator binds tighter than a comparison, and `&` tighter than `|`.
**/
enum abstract RubyLevel(Int) {
	/** Text that is not a plain operator expression: an assignment, a modifier, a call without parentheses, a `do` block. **/
	var Opaque = 0;

	var LogicalOr = 1;
	var LogicalAnd = 2;
	var Equality = 3;
	var Comparison = 4;
	var BitOr = 5;
	var BitAnd = 6;
	var Shift = 7;
	var Additive = 8;
	var Multiplicative = 9;

	/** `!x`, `-x`, `~x`. **/
	var Unary = 10;

	/** A name, a literal, a call, or text in brackets. It can be a receiver. **/
	var Primary = 11;

	@:op(A < B) static function lessThan(left:RubyLevel, right:RubyLevel):Bool;

	inline function new(level:Int) {
		this = level;
	}

	/** The next tighter level. **/
	public inline function tighter():RubyLevel {
		return new RubyLevel(this + 1);
	}
}

/**
	The precedence rules for Ruby text that is put next to an operator.

	`RubyASTPrinter` writes parentheses around each operator node, so only raw
	text can lose its grouping there. The template printer
	(`rails.RailsTemplateCode`) writes parentheses only where Ruby needs them.
	Both use this table, so there is one answer to "does this operand need
	parentheses here".
**/
class RubyPrecedence {
	static final BINARY:Map<String, RubyLevel> = [
		"||" => LogicalOr,
		"&&" => LogicalAnd,
		"==" => Equality,
		"!=" => Equality,
		"<" => Comparison,
		"<=" => Comparison,
		">" => Comparison,
		">=" => Comparison,
		"|" => BitOr,
		"^" => BitOr,
		"&" => BitAnd,
		"<<" => Shift,
		">>" => Shift,
		"+" => Additive,
		"-" => Additive,
		"*" => Multiplicative,
		"/" => Multiplicative,
		"%" => Multiplicative
	];

	/** The level of a binary operator. An operator that is not in the table is `Opaque`, so it always gets parentheses. **/
	public static function binary(op:String):RubyLevel {
		var level = BINARY.get(op);
		return level == null ? Opaque : level;
	}

	/** The loosest level that the left operand of `op` can have without parentheses. `==` and `!=` do not chain in Ruby. **/
	public static function leftOperand(op:String):RubyLevel {
		var level = binary(op);
		return level == Opaque ? Primary : level == Equality ? level.tighter() : level;
	}

	/** The loosest level that the right operand of `op` can have without parentheses. **/
	public static function rightOperand(op:String):RubyLevel {
		var level = binary(op);
		return level == Opaque ? Primary : level.tighter();
	}

	/** `code` of the given level, in parentheses when it is looser than `required`. **/
	public static function group(code:String, level:RubyLevel, required:RubyLevel):String {
		return level < required ? "(" + code + ")" : code;
	}

	/** Raw Ruby text, in parentheses when its outermost operator is looser than `required`. **/
	public static function groupText(code:String, required:RubyLevel):String {
		return group(code, ofText(code), required);
	}

	/**
		The text of `op value`. Ruby reads `-` and a digit as one literal, so
		`-(2.abs)` needs its parentheses and `-2` is a literal.
	**/
	public static function prefix(op:String, code:String, level:RubyLevel):String {
		return op + (op == "-" && ~/^[0-9]/.match(code) && !isNumber(code) ? "(" + code + ")" : group(code, level, Unary));
	}

	/** The level of `prefix(op, code, level)`. **/
	public static function ofPrefix(op:String, code:String):RubyLevel {
		return op == "-" && isNumber(code) ? Primary : Unary;
	}

	/**
		The level that a `{0}` placeholder of a raw Ruby template needs, from the
		template text on each side of it: `{0}.count` needs a receiver,
		`x && {0}` the right operand of `&&`, and `call({0}, 1)` accepts any
		expression.
	**/
	public static function placeholder(before:String, after:String):RubyLevel {
		var operatorBefore = ~/(?:^|\s)([-+*\/%&|^<>=!]+)\s+$/;
		var operatorAfter = ~/^\s+([-+*\/%&|^<>=!]+)\s/;
		var delimitedBefore = ~/(?:^|[(\[,;]|[({|\[,:]\s+|=>\s+|\n\s*|[^=!<>]=\s+|#\{)$/;
		var delimitedAfter = ~/^(?:$|\s*[)\]},;\n]|\s+\})/;
		var left = operatorBefore.match(before)
			&& BINARY.exists(operatorBefore.matched(1)) ? rightOperand(operatorBefore.matched(1)) : delimitedBefore.match(before) ? Opaque : Primary;
		var right = operatorAfter.match(after)
			&& BINARY.exists(operatorAfter.matched(1)) ? leftOperand(operatorAfter.matched(1)) : delimitedAfter.match(after) ? Opaque : Primary;
		return left < right ? right : left;
	}

	/**
		The level of raw Ruby text.

		It reads operands with a known binary operator between each two of them,
		`a.b(c) && !d`. Every other text is `Opaque`: parentheses around a complete
		expression do not change it, so the answer "unknown" is always safe.
	**/
	public static function ofText(code:String):RubyLevel {
		var words = readWords(code);
		if (words == null || words.length % 2 == 0) {
			return Opaque;
		}
		var level = Primary;
		for (index in 0...words.length) {
			var next = index % 2 == 1 ? binary(words[index]) : ofOperand(words[index]);
			if (next < level) {
				level = next;
			}
		}
		return level;
	}

	static function ofOperand(word:String):RubyLevel {
		var operand = ~/^(?:[!~]|-(?!>))+/.replace(word, "");
		if (!~/^(?:->|::?)?(?:[A-Za-z0-9_@$.]|::|&\.|[?!](?=$|[.(\[{&])|\(\)|\[\]|\{\}|"")+$/.match(operand)
			|| operand.indexOf("..") != -1) {
			return Opaque;
		}
		return operand == word || (word == "-" + operand && isNumber(operand)) ? Primary : Unary;
	}

	static function isNumber(code:String):Bool {
		return ~/^[0-9][0-9_]*(?:\.[0-9_]+)?(?:[eE][-+]?[0-9]+)?$/.match(code);
	}

	/**
		The words of `code` outside brackets and quotes, or null when it cannot
		be read. A bracket pair becomes `()`, `[]`, or `{}`, a quoted text becomes
		`""`, and a block joins the call before it.
	**/
	static function readWords(code:String):Null<Array<String>> {
		var words:Array<String> = [];
		var word = "";
		var index = 0;
		while (index < code.length) {
			var char = code.charAt(index);
			switch (char) {
				case " " | "\t" | "\n":
					if (word != "") {
						words.push(word);
						word = "";
					}
					index++;
				case "(" | "[" | "{":
					var end = skipBrackets(code, index);
					if (end == -1) {
						return null;
					}
					if (char == "{" && word == "" && words.length % 2 == 1) {
						word = words.pop();
					}
					word += char + (char == "(" ? ")" : char == "[" ? "]" : "}");
					index = end;
				case "\"" | "'":
					var end = skipQuoted(code, index);
					if (end == -1) {
						return null;
					}
					word += "\"\"";
					index = end;
				case _:
					word += char;
					index++;
			}
		}
		if (word != "") {
			words.push(word);
		}
		return words;
	}

	/** The index after the bracket that closes the one at `start`, or -1. **/
	static function skipBrackets(code:String, start:Int):Int {
		var index = start + 1;
		// The last character that is not a space: a `/` after an operand divides, any other `/` opens a regular expression.
		var last = "(";
		while (index < code.length) {
			var char = code.charAt(index);
			var end = switch (char) {
				case ")" | "]" | "}": return index + 1;
				case "(" | "[" | "{": skipBrackets(code, index);
				case "\"" | "'": skipQuoted(code, index);
				case "/" if (!~/[A-Za-z0-9_)\]}"'?!]/.match(last)): skipQuoted(code, index);
				case _: index + 1;
			}
			if (end == -1) {
				return -1;
			}
			if (char != " ") {
				last = code.charAt(end - 1);
			}
			index = end;
		}
		return -1;
	}

	/** The index after the quote that closes the one at `start`, or -1. **/
	static function skipQuoted(code:String, start:Int):Int {
		var quote = code.charAt(start);
		var index = start + 1;
		while (index < code.length) {
			var char = code.charAt(index);
			if (char == quote) {
				return index + 1;
			}
			if (char == "\\") {
				index += 2;
			} else if (char == "#" && quote != "'" && code.charAt(index + 1) == "{") {
				index = skipBrackets(code, index + 1);
				if (index == -1) {
					return -1;
				}
			} else {
				index++;
			}
		}
		return -1;
	}
}
