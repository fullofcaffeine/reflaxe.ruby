class B {
	public static var v:String = Log.add("B.v");

	static function __init__() {
		Log.add("B init " + (A.v != null));
	}
}
