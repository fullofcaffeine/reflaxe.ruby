private class Unit {
	public static var suffix = " m";
}

abstract Meters(Int) {
	public function new(value:Int) {
		this = value;
	}

	public function show():String {
		return this + Unit.suffix;
	}
}
