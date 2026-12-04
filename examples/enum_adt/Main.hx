// Language tour: enums whose constructors carry typed values.
//
// Demonstrates: Haxe enum constructors with required, optional, and no payloads.
// Mistake prevented: a value of the wrong type stored in a data object.
// In plain Ruby (general knowledge): a `Struct` or `Data` accepts any value,
// and the error appears later, where the value is used.
// Type safety: `Some` requires an `Int` payload and `None` accepts no payload;
// `Optional()` defaults its typed payload to null, while invalid constructors or
// payload types fail at Haxe compile time.
// Try it: change `Some(41)` to `Some("41")` -> String should be Int
// IntelliSense: editors should complete each constructor and its payload names
// directly from the enum declaration.
// Ruby output: generated Ruby data constructors backed by the hxruby data helper.
enum MaybeInt {
	None;
	Some(value:Int);
	Optional(?value:Int);
}

class Main {
	static function main():Void {
		var value = Some(41);
		var empty = None;
		var optional = Optional();
		Sys.println("constructed");
		switch (optional) {
			case Optional(value):
				Sys.println(value == null);
			case _:
				Sys.println(false);
		}
	}
}
