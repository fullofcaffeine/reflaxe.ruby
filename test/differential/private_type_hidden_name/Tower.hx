class Tower extends Ground {
	public static var mode = Mode.On;
	public static var count = std.Std.parseInt("3");

	public static function own():Int {
		return Std.value;
	}
}

private enum Mode {
	On;
}

private class Std {
	public static var value:Int = 7;
}
