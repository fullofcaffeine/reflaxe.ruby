// Checks that a closure made in a loop body captures the loop variable of that iteration,
// when the iterated value comes from a call (array, range bound), from Array.map, and for
// closures stored in a Map. From the 2026-11-29 compiler review.
class Main {
	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function arr():Array<Int>
		return [5, 6, 7];

	static function n():Int
		return 3;

	static function main() {
		var fs = [];
		for (x in arr())
			fs.push(() -> x);
		p([for (f in fs) f()]);
		fs = [];
		for (i in 0...n())
			fs.push(() -> i * 10);
		p([for (f in fs) f()]);
		fs = [];
		for (x in arr()) {
			var y = x + 1;
			fs.push(() -> y);
		}
		p([for (f in fs) f()]);
		var hs = arr().map(x -> () -> x * 2);
		p([for (f in hs) f()]);
		var names = ["a", "b"];
		var handlers = new Map<String, Void->String>();
		for (nm in names)
			handlers[nm] = () -> "handler:" + nm;
		p(handlers["a"]());
	}
}
