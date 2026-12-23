@:deprecated("Use String.")
typedef OldName = String;

// Warnings that Haxe itself prints: a deprecated type and an unused case
// during typing, and a deprecated function, which Haxe looks for after typing
// in every type of each compile.
class HaxeWarnings {
	@:deprecated("Use describe.")
	static function oldDescribe():OldName {
		return "old";
	}

	public static function describe(value:Int):String {
		var text = switch (value) {
			case 1: "one";
			case 1: "never";
			case _: "many";
		}
		return text + oldDescribe();
	}
}
