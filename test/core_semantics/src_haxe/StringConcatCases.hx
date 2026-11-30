/**
	String `+` must print a null operand as `null`.

	Haxe concatenation never fails on null: `"a" + null` is `"anull"`. Ruby
	`String#+` raises TypeError for nil, and RubyHx only converted an operand whose
	static type was not `String`. A `String` value can be null in Haxe, so every
	String operand that is not known to hold a value now falls back to `"null"`.
	Two operands that are both `Dynamic` are added by their runtime types.
**/
class StringConcatCases {
	static function absent():Null<String> {
		return null;
	}

	static function wrap(text:Null<String>):String {
		return "[" + text + "]";
	}

	static function join<T>(left:T, right:T):String {
		return "" + left + right;
	}

	public static function run():Void {
		var missing:String = absent();
		Sys.println("null right: " + ("a" + missing));
		Sys.println("null left: " + (missing + "b"));
		Sys.println('interpolated: x${missing}y');
		Sys.println("call result: " + ("s" + absent() + "!"));

		var lookup = new Map<String, String>();
		var names:Array<String> = [];
		Sys.println("map miss: " + ("v=" + lookup["k"]) + " array miss: " + ("e=" + names[0]));

		var text = "a";
		text += missing;
		Sys.println("compound: " + text);

		var count:Null<Int> = null;
		var list:Null<Array<Int>> = null;
		Sys.println("other types: " + ("i=" + count) + " " + ("l=" + list) + " " + wrap(null) + " " + join("a", "b"));

		// Present values keep ordinary concatenation.
		var first = "Ruby";
		var second = "Hx";
		Sys.println("present: " + (first + second) + " " + (first + " " + 3 + " " + 1.5 + " " + true));

		// `Dynamic` is the subject here: `+` chooses by the runtime operand types.
		var looseText:Dynamic = "s";
		var looseOne:Dynamic = 1;
		var looseTwo:Dynamic = 2;
		var looseNull:Dynamic = null;
		Sys.println("dynamic: " + Std.string(looseText + looseOne) + " " + Std.string(looseOne + looseText) + " " + Std.string(looseOne + looseTwo) + " "
			+ Std.string(looseText + looseNull) + " " + ("s" + looseNull));
	}
}
