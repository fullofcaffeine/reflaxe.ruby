// Checks Haxe classes that have the names of Ruby core constants (Queue, Comparable). From the
// 2026-11-29 architecture review.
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

class Main {
	static function main():Void {
		var q = new Queue();
		q.push(1);
		trace(q.size());
		trace(new Comparable().label());
	}
}
