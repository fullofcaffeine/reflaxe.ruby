// Checks that a closure made in a loop body captures the value that a body-local variable has
// in that iteration (while, for over an array, for over a range, for over map keys). A wrong result
// is the same last value from each closure. From the 2026-11-29 compiler review.
class Main {
	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function main() {
		var fs = [];
		var j = 0;
		while (j < 3) {
			var k = j * 10;
			fs.push(() -> k);
			j++;
		}
		p([for (f in fs) f()]);
		fs = [];
		for (x in [5, 6, 7]) {
			var y = x;
			fs.push(() -> y);
		}
		p([for (f in fs) f()]);
		fs = [];
		for (x in [5, 6, 7])
			fs.push(() -> x);
		p([for (f in fs) f()]);
		fs = [];
		for (i in 0...3) {
			var sq = i * i;
			fs.push(() -> sq);
		}
		p([for (f in fs) f()]);
		fs = [];
		for (k in ["a" => 1].keys()) {
			fs.push(() -> k.length);
		}
		p([for (f in fs) f()]);
		var gs = [];
		for (i in 0...3) {
			var acc = 0;
			gs.push(() -> {
				acc += i;
				return acc;
			});
		}
		p([for (g in gs) g() + g()]);
	}
}
