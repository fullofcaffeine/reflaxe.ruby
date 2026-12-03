enum EqualityShape {
	Dot;
	Circle(radius:Int);
}

class EqualityBox {
	public function new() {}
}

/**
	Haxe `==` compares arrays, structures, class instances, and enum values with
	arguments by identity. Ruby `Array#==`, `Hash#==`, and `Data#==` compare
	contents, so RubyHx used to answer `true` for two separate equal values.

	The snapshot pins the three shapes: `equal?` where the static type proves a
	reference type, plain `==` for value types, and `HXRuby.dynamic_equal?` only
	where the operands are Dynamic or a type parameter. The Array search methods
	follow the same rule. The `area_reference_equality` differential fixture
	holds the wide behavior matrix.
**/
class EqualityCases {
	static function same<T>(left:T, right:T):Bool {
		return left == right;
	}

	static function dynamicSame(left:Dynamic, right:Dynamic):Bool {
		return left == right;
	}

	static function text(value:String):String {
		return value + "";
	}

	public static function run():Void {
		var first = [1];
		var second = [1];
		var point = {x: 1};
		var twin = {x: 1};
		var box = new EqualityBox();
		var circle = Circle(1);
		var other = Circle(1);
		Sys.println('identity: ${first == second} ${first != second} ${point == twin} ${point == point} ${box == new EqualityBox()}');
		Sys.println('value: ${text("a") == text("a")} ${first.length == second.length} ${point == null} ${circle == Dot}');
		Sys.println('enum: ${circle == other} ${circle == circle} ${Type.enumEq(circle, other)}');
		Sys.println('dynamic: ${dynamicSame(first, second)} ${dynamicSame(first, first)} ${dynamicSame(text("a"), text("a"))} ${dynamicSame(1, 1.0)}');
		Sys.println('generic: ${same(point, twin)} ${same(point, point)} ${same(text("a"), text("a"))}');

		var lists = [first, second];
		Sys.println('search: ${lists.indexOf(second)} ${lists.lastIndexOf(first)} ${lists.contains(second)} ${lists.contains([1])} ${lists.remove([1])} ${lists.remove(first)}');
		var names = [text("a"), text("b")];
		Sys.println('search values: ${names.indexOf(text("b"))} ${names.contains(text("a"))} ${names.remove(text("a"))} ${[1.5].contains(1.5)}');
		var mixed:Array<Dynamic> = [first, text("a"), 1];
		Sys.println('search dynamic: ${mixed.indexOf(second)} ${mixed.indexOf(first)} ${mixed.indexOf(text("a"))} ${mixed.contains(1)}');
	}
}
