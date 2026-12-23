class Log {
	public static var lines:Array<String> = [];

	public static function add(s:String):String {
		lines.push(s);
		return s;
	}
}
