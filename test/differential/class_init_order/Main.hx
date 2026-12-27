// `static function __init__` (bead haxe_ruby-jlqg.113): its code was not written at all. Haxe runs it
// once, after the static variables of its own class and before those of the next class.
class Main {
	static var s = J.n("Main.s", 1);

	static function __init__() {
		Sys.println("Main.init s=" + s);
	}

	static function main() {
		Sys.println("main");
		Sys.println(Alpha.v + " " + Bare.get() + " " + Yak.bareSeen + " " + Zed.k);
		Kinds.show();
		Sys.println(Reflect.hasField(Alpha, "__init__"));
		Sys.println(Type.getClassFields(Alpha).join(","));
	}
}
