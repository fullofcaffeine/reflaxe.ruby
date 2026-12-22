package views;

/** Inline functions whose bodies have a temporary: Haxe leaves a block, which the ordinary compiler lowers. **/
class Steps {
	public static inline function stepped(value:Int):Int {
		var next = value + 1;
		return next * next;
	}
}
