// Checks Haxe classes that have the names of Ruby core and standard library constants. At the
// root (Queue, Comparable, Set, URI) the class must not reopen the Ruby constant, and its file
// must not replace a standard library feature (set.rb, uri.rb). In a package (shadow.Process,
// shadow.URI, shadow.Queue) the class must not hide the Ruby constant from the code that the
// compiler emits for Sys and StringTools in the same package. From the 2026-11-29 architecture
// review.
import shadow.User;

class Queue {
	var items:Array<Int> = [];

	public function new() {}

	public function push(x:Int):Void
		items.push(x);

	public function size():Int
		return items.length;
}

class Comparable {
	public function new() {}

	public function label():String
		return "mine";
}

class Set {
	public function new() {}

	public function label():String
		return "my set";
}

class URI {
	public function new() {}

	public function label():String
		return "my uri";
}

class Main {
	static function main():Void {
		var q = new Queue();
		q.push(1);
		trace(q.size());
		trace(new Comparable().label());
		trace(new Set().label() + "/" + new URI().label());
		// These calls compile to Ruby's URI, Time, and Dir in the root scope.
		trace(StringTools.urlEncode("a/b"));
		trace(Sys.time() > 0);
		trace(Type.getClassName(Queue) + "/" + Type.getClassName(URI));
		User.run();
	}
}
