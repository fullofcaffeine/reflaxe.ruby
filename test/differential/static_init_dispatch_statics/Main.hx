// The accepted difference of bead haxe_ruby-jlqg.44: code that a static initializer calls reads a
// static variable of a class that Haxe initializes later. Haxe gives null. Ruby loads that class
// first, so it gives the value. `label` is reached through an interface and an override, and
// `Maker.make` through an instance method.
class Main {
	static function main() {
		Sys.println(Alpha.text + " " + Alpha.over);
		Sys.println(Deep.value);
		Sys.println(Yard.size + " " + Zoo.size);
	}
}

class Deep {
	public static var value = new Maker().make();
}

class Maker {
	public function new() {}

	public function make():String {
		return "widget" + Later.size;
	}
}
