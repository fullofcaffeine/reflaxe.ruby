// Records the order in which the static initializers run.
class Journal {
	public static var lines:Array<String> = [];

	public static function note(label:String, value:Int):Int {
		lines.push(label);
		return value;
	}
}
