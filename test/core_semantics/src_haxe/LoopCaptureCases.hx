/**
	A closure made in a loop body must capture the locals of its own pass.

	A Haxe loop body is a scope, so a local declared in it (the `for` variable
	included) is a new variable in every pass. A Ruby `while` has no scope: RubyHx
	used to emit one, and every closure then saw the last value. A loop whose pass
	locals are captured now runs as a block (`0.step do ... end`), where `break`,
	`next`, and `return` keep their meaning. A loop with no capture keeps the
	plain `while`; `plainLoop` pins that.
**/
class LoopCaptureCases {
	static function values():Array<Int> {
		return [5, 6, 7];
	}

	static function calls(makers:Array<Void->Int>):String {
		return [for (maker in makers) maker()].join(",");
	}

	/** `return` in a block-form loop must leave the method, not only the pass. **/
	static function firstOver(limit:Int, makers:Array<Void->Int>):Int {
		for (value in values()) {
			makers.push(() -> value);
			if (value > limit) {
				return value * 100;
			}
		}
		return -1;
	}

	static function plainLoop():Int {
		var sum = 0;
		for (value in values()) {
			var twice = value * 2;
			sum += twice;
		}
		return sum;
	}

	public static function run():Void {
		var count = values().length;

		var makers:Array<Void->Int> = [];
		for (value in values()) {
			makers.push(() -> value);
		}
		Sys.println('capture for-in: ${calls(makers)}');

		makers = [];
		for (index in 0...count) {
			makers.push(() -> index * 10);
		}
		Sys.println('capture range: ${calls(makers)}');

		makers = [];
		var step = 0;
		while (step < count) {
			var square = step * step;
			makers.push(() -> square);
			step++;
		}
		Sys.println('capture while: ${calls(makers)}');

		// `continue` in a post-test loop must still reach the condition.
		makers = [];
		var turn = 0;
		do {
			var seen = turn;
			turn++;
			if (seen == 1) {
				continue;
			}
			makers.push(() -> seen);
		} while (turn < count);
		Sys.println('capture do-while: ${calls(makers)} turn=$turn');

		makers = [];
		for (row in 0...count) {
			for (value in values()) {
				if (value == 6) {
					continue;
				}
				if (row == 2) {
					break;
				}
				makers.push(() -> row * 100 + value);
			}
		}
		Sys.println('capture nested: ${calls(makers)}');

		// Each closure owns the counter of its pass and keeps it between calls.
		var counters:Array<Void->Int> = [];
		for (index in 0...count) {
			var total = 0;
			counters.push(() -> {
				total += index;
				return total;
			});
		}
		Sys.println('capture mutate: ${[for (counter in counters) counter() + counter()].join(",")}');

		makers = [];
		Sys.println('capture return: ${firstOver(5, makers)} ${calls(makers)}');
		Sys.println('no capture: ${plainLoop()}');
	}
}
