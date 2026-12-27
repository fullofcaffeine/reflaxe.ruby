/** Shared by the cases that need a class with no Ruby constant. */
@:rubyNoEmit
class Marker {
	public static var count:Int = 0;

	public static function label():String
		return "marker";

	public function new() {}
}
