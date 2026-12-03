// Switch lowering smoke.
//
// Demonstrates: switching over primitive values and Haxe enums.
// Type safety: enum cases are checked against `Color`; misspelled or impossible
// enum branches fail in Haxe rather than becoming Ruby condition bugs.
// IntelliSense: editors should complete `Red`, `Green`, and `Blue` in the enum
// switch and know `number` is an `Int`.
// Ruby output: normal Ruby `case` expressions/statements with stable enum tags.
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
