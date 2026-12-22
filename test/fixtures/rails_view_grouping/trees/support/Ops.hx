package support;

/** Inline functions: Haxe copies the argument tree into the body, without parentheses. **/
class Ops {
	public static inline function not(value:Bool):Bool {
		return !value;
	}

	public static inline function and(first:Bool, second:Bool):Bool {
		return first && second;
	}

	public static inline function sub(first:Int, second:Int):Int {
		return first - second;
	}

	public static inline function scale(value:Int, by:Int):Int {
		return value * by;
	}

	/** A body with a temporary: the call becomes a block, which the ordinary compiler lowers. **/
	public static inline function stepped(value:Int):Int {
		var twice = value + value;
		return twice;
	}
}

/** Operators of an abstract, inlined in the same way. **/
abstract Flag(Bool) {
	public inline function new(value:Bool) {
		this = value;
	}

	public inline function on():Bool {
		return this;
	}

	@:op(A * B) inline function and(other:Flag):Flag {
		return new Flag(this && other.on());
	}

	@:op(!A) inline function negate():Flag {
		return new Flag(!this);
	}
}
