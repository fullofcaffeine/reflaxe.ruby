package shop;

/** A function of the application that changes a value: a view must run it once for each call. **/
class Counter {
	public static function add(to:Array<String>, value:String):String {
		to.push(value);
		return value + to.length;
	}

	/** Haxe lets an Int into a Float, and Ruby keeps the Integer. **/
	public static function weight():Float {
		return 7;
	}
}
