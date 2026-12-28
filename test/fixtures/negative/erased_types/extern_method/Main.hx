@:rubyNoEmit extern class Erased {
	public static function label():String;
}

class Main {
	static function main() {
		var f = Erased.label;
		Sys.println(f());
	}
}
