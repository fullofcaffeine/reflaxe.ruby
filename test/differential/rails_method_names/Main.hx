// Checks a class of the user that has a method with the name of a Rails method.
// `head` answers a controller request with a status, so the compiler wrote the
// String argument of every method `head` as a Ruby Symbol: "/x" became :x.
class Http {
	public function new() {}

	public function head(path:String):String {
		return "HEAD " + path;
	}
}

class Paths {
	public static function head(path:String):String {
		return path.charAt(0);
	}
}

class Main {
	static function main():Void {
		Sys.println(new Http().head("/x"));
		Sys.println(Paths.head("/x"));
	}
}
