package reflaxe.ruby.ast;

/**
	The Ruby symbol-literal writer for code that the compiler emits as text.

	A name that Ruby accepts as a bare symbol, such as `title`, `save!`,
	`admin?`, `name=`, or the instance variable name `@count`, becomes `:title`.
	Every other value becomes a quoted symbol such as `:"data-id"`, and
	`RubyStringLiteral.quote` writes the quoted part so the symbol cannot
	interpolate. The AST printer applies the same rule to `RubySymbol`.

	The compiler root and the Rails declaration modules share this one rule.
	Callers import the function by name
	(`import reflaxe.ruby.ast.RubySymbolLiteral.rubySymbolLiteral;`) so that call
	sites stay unqualified.
**/
class RubySymbolLiteral {
	/** Returns `value` as a Ruby symbol literal, quoted only when a bare symbol is not valid. **/
	public static function rubySymbolLiteral(value:String):String {
		return ":" + (isSimpleRubySymbol(value) ? value : RubyStringLiteral.quote(value));
	}

	static function isSimpleRubySymbol(value:String):Bool {
		if (value == null || value.length == 0) {
			return false;
		}
		var first = value.charCodeAt(0);
		if (first == "@".code) {
			return isRubyVariableSymbol(value);
		}
		if (!isRubyIdentStart(first)) {
			return false;
		}
		var limit = value.length;
		var last = value.charAt(value.length - 1);
		if (last == "!" || last == "?" || last == "=") {
			limit--;
		}
		for (i in 1...limit) {
			if (!isRubyIdentPart(value.charCodeAt(i))) {
				return false;
			}
		}
		return true;
	}

	/** True for `@name` or `@@name`, an instance or class variable name; such a symbol takes no suffix. **/
	static function isRubyVariableSymbol(value:String):Bool {
		var start = StringTools.startsWith(value, "@@") ? 2 : 1;
		if (start >= value.length || !isRubyIdentStart(value.charCodeAt(start))) {
			return false;
		}
		for (i in start + 1...value.length) {
			if (!isRubyIdentPart(value.charCodeAt(i))) {
				return false;
			}
		}
		return true;
	}

	static function isRubyIdentStart(code:Int):Bool {
		return code == 95 || (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
	}

	static function isRubyIdentPart(code:Int):Bool {
		return isRubyIdentStart(code) || (code >= 48 && code <= 57);
	}
}
