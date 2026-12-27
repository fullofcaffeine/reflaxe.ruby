import haxe.macro.Context;
import haxe.macro.Expr;

class Built {
	/** Code with the lines of this file. **/
	public static macro function fail():Expr {
		return macro {
			var reason = "macro";
			throw reason; // raise:macro
		};
	}

	/** The same code without a place of its own. **/
	public static macro function failHere():Expr {
		return {expr: EThrow(macro "local"), pos: Context.currentPos()};
	}
}
