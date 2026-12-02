// Checks that each pass of a loop gives a closure its own copy of the locals that the loop body
// declares: for over an array, for over a range with a bound known only at run time, while and
// do/while with a body local, nested loops, a catch variable, capture together with
// break/continue/return, a closure that changes its captured local, and loops in a closure.
// The last cases have no capture and must keep their plain `while` form.
// A wrong result is the same last value from each closure. From the 2026-11-29 compiler review
// (COR-1).
class Main {
	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function arr():Array<Int>
		return [5, 6, 7];

	static function n():Int
		return 4;

	static function calls(fs:Array<Void->Int>):Array<Int>
		return [for (f in fs) f()];

	// `return` in a loop body with a capture must leave the method, not only the loop pass.
	static function firstOver(limit:Int, fs:Array<Void->Int>):Int {
		for (x in arr()) {
			fs.push(() -> x);
			if (x > limit)
				return x * 100;
		}
		return -1;
	}

	static function returnFromWhile(fs:Array<Void->Int>):String {
		var i = 0;
		while (true) {
			var here = i;
			fs.push(() -> here);
			if (i == 2)
				return "left at " + i;
			i++;
		}
	}

	static function main() {
		// for over an array from a call
		var fs:Array<Void->Int> = [];
		for (x in arr())
			fs.push(() -> x);
		p(calls(fs));

		// for over a range with a run-time bound
		fs = [];
		for (i in 0...n())
			fs.push(() -> i * 10);
		p(calls(fs));

		// while with a body local
		fs = [];
		var j = 0;
		while (j < n()) {
			var k = j * j;
			fs.push(() -> k);
			j++;
		}
		p(calls(fs));
		p(j);

		// do/while with a body local, and continue that must reach the test
		fs = [];
		var d = 0;
		do {
			var seen = d;
			d++;
			if (seen == 1)
				continue;
			fs.push(() -> seen);
		} while (d < n());
		p(calls(fs));
		p(d);

		// do/while runs once when the test is false at the start
		fs = [];
		var once = 10;
		do {
			var v = once;
			fs.push(() -> v);
			once++;
		} while (once < 5);
		p(calls(fs));

		// nested loops: the inner closure sees both loop variables of its pass
		fs = [];
		for (a in 0...n())
			for (b in arr())
				if (a < 2)
					fs.push(() -> a * 100 + b);
		p(calls(fs));

		// nested loops: only the outer local is captured, in the inner loop
		fs = [];
		for (a in 0...n()) {
			var base = a * 1000;
			var t = 0;
			while (t < 2) {
				fs.push(() -> base + 1);
				t++;
			}
		}
		p(calls(fs));

		// capture with break and continue
		fs = [];
		var visited = [];
		for (x in [1, 2, 3, 4, 5, 6].concat(arr())) {
			if (x % 2 == 0)
				continue;
			if (x > 5)
				break;
			var odd = x;
			fs.push(() -> odd);
			visited.push(x);
		}
		p(calls(fs));
		p(visited);

		// break in a nested loop leaves only that loop
		fs = [];
		for (a in 0...n()) {
			for (b in arr()) {
				if (b == 6)
					break;
				fs.push(() -> a + b);
			}
			fs.push(() -> -a);
		}
		p(calls(fs));

		// return in a captured loop
		fs = [];
		p(firstOver(5, fs));
		p(calls(fs));
		fs = [];
		p(firstOver(50, fs));
		p(calls(fs));
		fs = [];
		p(returnFromWhile(fs));
		p(calls(fs));

		// a closure changes its captured local: each closure owns one counter
		var gs:Array<Void->Int> = [];
		for (i in 0...n()) {
			var acc = 0;
			gs.push(() -> {
				acc += i;
				return acc;
			});
		}
		p([for (g in gs) g() + g()]);

		// the body changes the local after the closure is made: the closure sees the change
		fs = [];
		for (x in arr()) {
			var late = x;
			fs.push(() -> late);
			late += 1000;
		}
		p(calls(fs));

		// two closures of one pass share the local
		var incs:Array<Void->Void> = [];
		fs = [];
		for (x in arr()) {
			var shared = x;
			incs.push(() -> shared++);
			fs.push(() -> shared);
		}
		incs[0]();
		incs[0]();
		incs[2]();
		p(calls(fs));

		// a variable of the enclosing function stays shared between passes
		fs = [];
		var total = 0;
		for (x in arr()) {
			total += x;
			fs.push(() -> total + x);
		}
		p(calls(fs));
		p(total);

		// a catch variable in a loop body
		var ss:Array<Void->String> = [];
		for (x in arr()) {
			try {
				if (x != 6)
					throw "err" + x;
			} catch (e:String) {
				ss.push(() -> e);
			}
		}
		p([for (s in ss) s()]);

		// a loop with a capture, in a closure: return leaves that closure only
		var find = function(limit:Int):Int {
			var made:Array<Void->Int> = [];
			for (x in arr()) {
				made.push(() -> x);
				if (x > limit)
					return made[0]() + x;
			}
			return made.length;
		};
		p(find(5));
		p(find(9));

		// map keys and map values
		ss = [];
		var m = ["a" => 1, "b" => 2];
		var keys = [for (key in m.keys()) key];
		keys.sort(Reflect.compare);
		for (key in keys)
			ss.push(() -> key + m[key]);
		p([for (s in ss) s()]);

		// no capture: closures here use only their own arguments or outer variables
		var sum = 0;
		for (x in arr())
			sum += x;
		var w = 0;
		while (w < n()) {
			var twice = w * 2;
			sum += twice;
			w++;
		}
		var add = (q:Int) -> q + sum;
		for (x in arr())
			sum = add(x);
		p(sum);
		p(arr().map(x -> x + 1));
	}
}
