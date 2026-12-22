package views;

/** Inline rules: Haxe copies the argument tree into the body, without parentheses. **/
class Rules {
	public static inline function denied(allowed:Bool):Bool {
		return !allowed;
	}

	public static inline function left(limit:Int, used:Int):Int {
		return limit - used;
	}
}

/** A Ruby fragment facade: the template of each function is an operator or a method call around the value. **/
@:rubyNoEmit
@:rubyAllowRaw
extern class Fragments {
	@:rubyExtensionExpr({schema: 1, template: "{0}.to_s.length"})
	public static function digits(value:Int):Int;

	@:rubyExtensionExpr({schema: 1, template: "{0} || {1}"})
	public static function either(first:Bool, second:Bool):Bool;
}
