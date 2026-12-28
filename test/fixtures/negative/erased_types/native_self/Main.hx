@:rubyNoEmit @:native("self") extern class SelfType {}

class Main {
	static function main() {
		Sys.println(Std.isOfType("text", SelfType));
	}
}
