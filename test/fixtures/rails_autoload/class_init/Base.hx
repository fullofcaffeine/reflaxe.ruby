class Base {
	public function new() {}

	public function tag():String
		return "base";

	static function __init__() {
		var k:Class<Base> = Kid;
		Log.add("Base init " + (k != null));
	}
}
