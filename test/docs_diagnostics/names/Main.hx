// The correct source of the two name collisions in docs/compiler-correctness.md.
class Labels {
	public static function fooBar():String {
		return "one";
	}

	public static function other():String {
		return "two";
	}
}

class FooBar {
	public static final label = "three";
}

class Other {
	public static final label = "four";
}

class Main {
	static function main():Void {
		Sys.println([Labels.fooBar(), Labels.other(), FooBar.label, Other.label].join(" "));
	}
}
