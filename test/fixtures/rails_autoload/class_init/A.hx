class A {
	public static var v:String = Log.add("A.v");

	static function __init__() {
		Log.add("A init " + (B.v != null));
	}
}
