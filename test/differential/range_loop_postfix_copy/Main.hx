// Checks statements that copy a postfix step of a local: the `var i = g++` that starts every
// `for (i in a...b)` pass, the `key = current++` of an Array key-value loop, and the same shapes
// written by hand. The compiler emits the copy and then the step as two statements, with no
// `tap` block per pass. Each case prints what the loop does when the body leaves early, changes
// the bounds, nests, or makes closures. For bead haxe_ruby-d4ue.4.
class Main {
	static function bound(n:Int):Int {
		return n;
	}

	static function range(from:Int, to:Int):String {
		var seen = [];
		for (i in from...to) {
			seen.push(i);
		}
		return seen.join(",") + "|" + seen.length;
	}

	static function breakAndContinue(n:Int):String {
		var out = [];
		for (i in 0...n) {
			if (i == 1) {
				continue;
			}
			if (i == 4) {
				break;
			}
			out.push(i);
		}
		return out.join(",");
	}

	// Haxe reads both bounds once, so a new value in the body changes nothing.
	static function changeBounds(n:Int):String {
		var start = 0;
		var out = [];
		for (i in start...n) {
			n = 2;
			start = 10;
			out.push(i);
		}
		return out.join(",") + "|" + n + "|" + start;
	}

	static function nested(n:Int):String {
		var out = [];
		for (i in 0...n) {
			for (j in i...n) {
				if (j == 3) {
					continue;
				}
				out.push(i * 10 + j);
			}
		}
		return out.join(",");
	}

	// Each closure keeps the loop variable of its own pass.
	static function closures(n:Int):String {
		var makers:Array<Void->Int> = [];
		for (i in 0...n) {
			if (i == 1) {
				continue;
			}
			makers.push(() -> i * 10);
			if (i == 3) {
				break;
			}
		}
		return [for (make in makers) make()].join(",");
	}

	static function firstSquareOver(n:Int, limit:Int):Int {
		for (i in 0...n) {
			if (i * i > limit) {
				return i;
			}
		}
		return -1;
	}

	static function closureReturn(n:Int):String {
		var find = function(limit:Int):Int {
			for (i in 0...n) {
				if (i > limit) {
					return i;
				}
			}
			return -1;
		};
		return find(1) + "," + find(99);
	}

	// The Array key-value loop reads the length again on every pass.
	static function keyValue(values:Array<Int>):String {
		var out = [];
		for (key => value in values) {
			if (key == 0) {
				values.push(99);
			}
			out.push(key + "=" + value);
		}
		return out.join(",");
	}

	static function keyValueClosures(values:Array<String>):String {
		var makers:Array<Void->String> = [];
		for (key => value in values) {
			makers.push(() -> key + value);
		}
		return [for (make in makers) make()].join(",");
	}

	// `x = x++` keeps the old value of `x`, so that shape keeps the value form.
	static function handWritten(start:Int):String {
		var counter = start;
		var a = counter++;
		var b = counter--;
		var c = counter--;
		var d;
		d = counter++;
		var e = 0;
		e = counter++;
		var x = start;
		x = x++;
		var y = start;
		y = y--;
		return [a, b, c, d, e, counter, x, y].join(",");
	}

	// A copy of a step keeps the value from before the step, and a closure that reads the stepped
	// local sees the value after it.
	static function capturedCounter(n:Int):String {
		var counter = 0;
		var read = () -> counter;
		var copies = [];
		for (_ in 0...n) {
			var copy = counter++;
			copies.push(copy + ":" + read());
		}
		return copies.join(",");
	}

	static function floatStep(start:Float):String {
		var ratio = start;
		var before = ratio++;
		return before + "," + ratio;
	}

	static function main() {
		Sys.println("range " + range(0, bound(5)));
		Sys.println("empty " + range(3, bound(3)));
		Sys.println("backwards " + range(5, bound(2)));
		Sys.println("negative " + range(-3, bound(2)));
		Sys.println("negative both " + range(bound(-5), bound(-2)));
		Sys.println("break continue " + breakAndContinue(bound(9)));
		Sys.println("change bounds " + changeBounds(bound(5)));
		Sys.println("nested " + nested(bound(4)));
		Sys.println("closures " + closures(bound(6)));
		Sys.println("return " + firstSquareOver(bound(10), 20) + " " + firstSquareOver(bound(3), 20));
		Sys.println("closure return " + closureReturn(bound(5)));
		Sys.println("key value " + keyValue([5, 6]));
		Sys.println("key value closures " + keyValueClosures(["a", "b", "c"]));
		Sys.println("hand written " + handWritten(bound(7)));
		Sys.println("captured counter " + capturedCounter(bound(3)));
		Sys.println("float step " + floatStep(1.5));
	}
}
