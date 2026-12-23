// The initializer runs code of a subclass, so no load order is right: the loader calls it later.
// Rails output has no loader and refuses such an initializer; there the value is a literal.
class Yard {
	public static var first:String = #if reflaxe_ruby_rails "yard of Oslo" #else open() #end;

	public function new() {}

	static function open():String {
		return "yard of " + Station.city();
	}
}
