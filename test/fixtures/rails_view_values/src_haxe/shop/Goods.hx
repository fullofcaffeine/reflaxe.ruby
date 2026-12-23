package shop;

enum Color {
	Red;
	Mixed(parts:Int);
}

class Price {
	final cents:Int;

	public function new(cents:Int) {
		this.cents = cents;
	}

	public function toString():String {
		return "<" + cents + " cents>";
	}
}

class Tag {
	public function new() {}
}

/** Values of Haxe types that a view prints. **/
class Goods {
	public static function price():Price {
		return new Price(5);
	}

	public static function tag():Tag {
		return new Tag();
	}

	public static function noPrice():Null<Price> {
		return null;
	}

	public static function color():Color {
		return Red;
	}

	public static function mixed():Color {
		return Mixed(2);
	}

	public static function stock():Map<String, Int> {
		return ["<b>" => 1];
	}

	public static function untypedDate():Dynamic {
		return Date.fromString("2026-01-02 03:04:05");
	}
}
