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
// constructors changes these numbers.
// A switch on a class value compares the class itself: Ruby `when String`
// would test instance-of, so the output is `case` / `when (type == String)`.
enum Color {
	Red;
	Green;
	Blue;
}

class Main {
	static function typeLabel(type:Class<Dynamic>):String {
		return switch (type) {
			case String: "string";
			case Array: "array";
			default: "other";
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

		Sys.println(typeLabel(String));
		Sys.println(typeLabel(Type.getClass([1])));
		Sys.println(typeLabel(Main));
	}
}
