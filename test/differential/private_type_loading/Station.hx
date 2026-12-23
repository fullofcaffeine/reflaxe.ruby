private interface Runs {
	function run():String;
}

private enum Mode {
	Local;
	Express(stops:Int);
}

private class Train implements Runs {
	public function new() {}

	public function run():String {
		return "train " + Std.string(Express(2));
	}
}

class Station extends Yard implements Runs {
	public static final last:Runs = new Train();

	static final modes = [Local, Express(3)];

	public static final opened = Yard.first + "!";

	public static function city():String {
		return "Oslo";
	}

	public static function mode():String {
		return Std.string(modes);
	}

	public function run():String {
		return "station";
	}
}
