// The private types of this module are written to nested files that reopen `class Nested`. Nested has a superclass, so its own file must load first;
// the private class is declared first on purpose.
private class Helper {
	public static function twice(v:Int):Int {
		return v * 2;
	}
}

private enum Mode {
	Fast;
	Slow;
}

class Nested extends ZBase {
	public function new() {
		super();
	}

	public function run():String {
		return Helper.twice(4) + " " + Std.string(Mode.Fast) + " " + label();
	}
}
