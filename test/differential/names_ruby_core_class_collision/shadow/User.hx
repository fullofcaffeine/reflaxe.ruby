package shadow;

// Classes in a package that have the names of Ruby constants. `User.run` is in the same Ruby
// module, so a Ruby constant lookup there finds a class of this package first.
class Process {
	public function new() {}

	public function label():String
		return "process";
}

class URI {
	public function new() {}

	public function label():String
		return "uri";
}

class Queue {
	public function new() {}

	public function label():String
		return "queue";
}

class Time {
	public function new() {}

	public function label():String
		return "time";
}

class User {
	public static function run():Void {
		trace(new Process().label() + "/" + new URI().label() + "/" + new Queue().label() + "/" + new Time().label());
		trace(StringTools.urlEncode("a/b"));
		trace(Sys.time() > 0);
		trace(Sys.getCwd().length > 0);
		trace(Type.getClassName(URI));
	}
}
