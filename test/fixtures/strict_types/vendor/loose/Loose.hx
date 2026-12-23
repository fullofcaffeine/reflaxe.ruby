package loose;

import haxe.macro.Expr;

/**
	A library that is as loosely typed as a real gem or browser API. None of its
	own code may be reported, also not the code that Haxe inlines or that a macro
	writes at the place of the call.
**/
class Loose {
	public static function row():Dynamic {
		return {name: "Ada"};
	}

	public static function rows():Array<Dynamic> {
		return [row()];
	}

	public static function each(use:Dynamic->Void):Void {
		use(row());
	}

	public static function show(value:Dynamic):String {
		return Std.string(value);
	}

	public static inline function inlineRow():Dynamic {
		return row();
	}

	public static inline function inlineName(value:Dynamic):String {
		var copy:Dynamic = value;
		return cast copy.name;
	}

	public static inline function inlineHas(value:{}, name:String):Bool {
		return Reflect.hasField(value, name);
	}

	/** All of this code gets the position of the call. **/
	public static macro function generated(value:Expr):Expr {
		return macro @:pos(haxe.macro.Context.currentPos()) {
			var copy:Dynamic = $value;
			Reflect.setField(copy, "seen", true);
			(untyped copy.name : Dynamic);
			(cast copy.name : String);
		};
	}
}
