// Language tour: exhaustive switch.
//
// Demonstrates: switching over primitive values and Haxe enums.
// Mistake prevented: a forgotten case. Haxe rejects an enum switch that does
// not handle every constructor.
// In plain Ruby (general knowledge): a `case` with no matching `when` and no
// `else` returns nil without an error.
// Type safety: enum cases are checked against `Color`; misspelled or impossible
// enum branches fail in Haxe rather than becoming Ruby condition bugs.
// Try it: delete the `case Blue:` branch in `main` -> Unmatched patterns: Blue
// IntelliSense: editors should complete `Red`, `Green`, and `Blue` in the enum
// switch and know `number` is an `Int`.
// Ruby output: Ruby `case` statements. An enum switch compares the
// constructor's position: `case color.__hx_index` with `when 0`, `when 1`,
// `when 2`. The position follows declaration order, so reordering the
// constructors changes these numbers. Ruby jumps to an integer `when` in one
// step, and a null subject fails as it does on other Haxe targets; a `when`
// per constructor class would test each class in turn and send null to the
// `else` branch. The arguments of a matched constructor
// are read straight into the pattern variables (`radius = shape.radius`); an
// argument that no pattern of the switch uses is not read.
// A switch on a class value compares the class itself: Ruby `when String`
// would test instance-of, so the output is `case` / `when (type == String)`.
enum Color {
	Red;
	Green;
	Blue;
}

// A constructor with arguments: the pattern names each argument it uses.
enum Shape {
	Circle(radius:Float);
	Rect(width:Float, height:Float);
}

class Main {
	static function typeLabel(type:Class<Dynamic>):String {
		return switch (type) {
			case String: "string";
			case Array: "array";
			default: "other";
		}
	}

	static function describe(shape:Shape):String {
		return switch (shape) {
			case Circle(radius): "circle of radius " + radius;
			case Rect(width, height) if (width == height): "square of side " + width;
			case Rect(width, _): "rectangle of width " + width;
		}
	}

	static function main():Void {
		var number = 2;
		switch (number) {
			case 1:
				Sys.println("one");
			case 2:
				Sys.println("two");
			default:
				Sys.println("other");
		}

		var color = Green;
		switch (color) {
			case Red:
				Sys.println("red");
			case Green:
				Sys.println("green");
			case Blue:
				Sys.println("blue");
		}

		Sys.println(describe(Circle(2)));
		Sys.println(describe(Rect(3, 3)));
		Sys.println(describe(Rect(4, 1)));

		Sys.println(typeLabel(String));
		Sys.println(typeLabel(Type.getClass([1])));
		Sys.println(typeLabel(Main));
	}
}
