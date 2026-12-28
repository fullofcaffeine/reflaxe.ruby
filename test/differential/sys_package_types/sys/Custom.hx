package sys;

// A package name alone must never erase an ordinary Haxe declaration.
interface Label {
	function label():String;
}

enum Kind {
	Part;
}

class Custom implements Label {
	public function new() {}

	public function label():String {
		return "ok";
	}
}
