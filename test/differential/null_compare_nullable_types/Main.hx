// Ordered comparison of Strings behind `Null<String>` and a typedef, also with
// null. `null_compare` checks the type String itself.
typedef Name = String;

class Main {
	static function maybe(value:String):Null<String> {
		return value;
	}

	static function name(value:String):Name {
		return value;
	}

	static function main() {
		var text = "b";
		for (value in ["a", "b", "c", null]) {
			Sys.println([
				maybe(value) < text,
				maybe(value) <= text,
				maybe(value) > text,
				maybe(value) >= text
			].join(" "));
			Sys.println([text < name(value), text <= name(value), text > name(value), text >= name(value)].join(" "));
		}
		Sys.println(maybe(null) <= name(null));
		Sys.println(maybe(null) < name(null));
	}
}
