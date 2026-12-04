// Language tour: enums whose constructors carry typed values.
//
// Demonstrates: Haxe enum constructors with required, optional, and no
// payloads, read back through a `switch` that must handle every constructor.
// Mistake prevented: a value of the wrong type stored in a data object, and a
// constructor that a `switch` forgets.
// In plain Ruby (general knowledge): a `Struct` or `Data` accepts any value,
// and the error appears later, where the value is used. A `case` with no
// matching `when` returns nil.
// Type safety: `Some` requires an `Int` payload and `None` accepts no payload;
// `Optional()` defaults its typed payload to null. `describe` has no `case _`
// and no `default`, so the compiler checks that the switch names every
// constructor, and each branch reads its payload with the declared type.
// Try it: change `Some(41)` to `Some("41")` -> String should be Int
// Try it: delete the `case None:` line in `describe`
// -> Unmatched patterns: None
// IntelliSense: editors should complete each constructor and its payload names
// directly from the enum declaration; `value` is `Int` in the `Some` branch
// and `Null<Int>` in the `Optional` branch.
// Ruby output: generated Ruby data constructors backed by the hxruby data
// helper, and a Ruby `case` over the constructor's position.
enum MaybeInt {
	None;
	Some(value:Int);
	Optional(?value:Int);
}

class Main {
	static function describe(maybe:MaybeInt):String {
		return switch (maybe) {
			case None: "none";
			case Some(value): "some " + (value + 1);
			case Optional(value): value == null ? "optional, empty" : "optional " + value;
		}
	}

	static function main():Void {
		var values = [Some(41), None, Optional(), Optional(7)];
		for (maybe in values) {
			Sys.println(describe(maybe));
		}
	}
}
