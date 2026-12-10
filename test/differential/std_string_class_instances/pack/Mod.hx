package pack;

// A module with several types: the Haxe name of each is `pack.<Type>`, and a private type
// gets the module name as a hidden package (`pack._Mod.Hidden`).
class Mod {
	public function new() {}
}

class SubType {
	public function new() {}
}

interface Marker {}

private class Hidden implements Marker {
	public function new() {}
}

class MakeHidden {
	public static function make():Marker
		return new Hidden();
}

enum PackEnum {
	Wrap(value:Mod);
}
