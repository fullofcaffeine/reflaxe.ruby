// Checks every loop over an Array that the compiler lowers to a Ruby block (`each` or `map`), and
// the nearby shapes that must keep the `while` form. Each case prints what the Haxe loop does when
// the body changes the array, replaces it, leaves early, or makes closures. For bead haxe_ruby-xq5l.12.
class Box {
	public var items:Array<Int>;

	public function new(items:Array<Int>) {
		this.items = items;
	}

	// The loop reads a field. Haxe copies the field value first, so a new array in the field does
	// not change the loop.
	public function replaceField():String {
		var seen = [];
		for (item in items) {
			if (item == 1) {
				items = [7, 8, 9, 10];
			}
			seen.push(item);
		}
		return seen.join(",") + "|" + items.join(",");
	}
}

class Main {
	static var calls = 0;

	static function make():Array<Int> {
		calls++;
		return [1, 2, 3, 4];
	}

	// `return` inside the loop leaves the function.
	static function firstOver(values:Array<Int>, limit:Int):Int {
		for (value in values) {
			if (value > limit) {
				return value;
			}
		}
		return -1;
	}

	// `return` inside the loop inside a closure leaves only the closure.
	static function closureReturn(values:Array<Int>):String {
		var find = function(limit:Int):Int {
			for (value in values) {
				if (value > limit) {
					return value;
				}
			}
			return -1;
		};
		return find(1) + "," + find(9);
	}

	static function breakAndContinue(values:Array<Int>):String {
		var out = [];
		for (value in values) {
			if (value == 2) {
				continue;
			}
			if (value == 4) {
				break;
			}
			out.push(value);
		}
		return out.join(",");
	}

	static function nestedBreak():String {
		var out = [];
		for (a in [1, 2, 3]) {
			for (b in [10, 20, 30]) {
				if (b == 20) {
					continue;
				}
				if (a == 2) {
					break;
				}
				out.push(a * b);
			}
			if (a == 3) {
				break;
			}
		}
		return out.join(",");
	}

	static function switchControl(values:Array<Int>):String {
		var out = [];
		for (value in values) {
			switch (value) {
				case 1:
					continue;
				case 3:
					break;
				default:
					out.push(value);
			}
		}
		return out.join(",");
	}

	// The body grows, shrinks, and rewrites the array that the loop reads.
	static function mutate():String {
		var out = [];
		var grow = [1, 2, 3];
		for (value in grow) {
			if (value < 3) {
				grow.push(value + 10);
			}
			out.push(value);
		}
		var shrink = [1, 2, 3, 4, 5];
		for (value in shrink) {
			if (value == 2) {
				shrink.pop();
				shrink.pop();
			}
			out.push(value);
		}
		var shift = [1, 2, 3, 4];
		for (value in shift) {
			if (value == 1) {
				shift.shift();
			}
			out.push(value);
		}
		var rewrite = [1, 2, 3];
		for (value in rewrite) {
			rewrite[2] = 30;
			out.push(value);
		}
		var cleared = [1, 2, 3];
		for (value in cleared) {
			cleared.resize(0);
			out.push(value);
		}
		return out.join(",");
	}

	// The loop reads a local directly, so a new array in that local changes the loop.
	static function replaceLocal():String {
		var out = [];
		var values = [1, 2, 3];
		for (value in values) {
			if (value == 1) {
				values = [7, 8, 9, 10];
			}
			out.push(value);
		}
		return out.join(",");
	}

	// A closure replaces the array that the loop reads.
	static function replaceLocalInClosure():String {
		var out = [];
		var values = [1, 2, 3];
		var swap = function() {
			values = [7, 8, 9, 10];
		};
		for (value in values) {
			if (value == 1) {
				swap();
			}
			out.push(value);
		}
		return out.join(",");
	}

	// A closure reads the array but never replaces it.
	static function readLocalInClosure():String {
		var out = [];
		var values = [1, 2, 3];
		var size = () -> values.length;
		for (value in values) {
			out.push(value * size());
		}
		return out.join(",");
	}

	static function closures():String {
		var readers = [];
		for (value in [1, 2, 3]) {
			var doubled = value * 2;
			readers.push(() -> value + ":" + doubled);
		}
		var writers = [];
		for (value in [1, 2, 3]) {
			var total = value;
			writers.push(() -> {
				total += 10;
				return total;
			});
		}
		var out = [for (reader in readers) reader()];
		for (writer in writers) {
			writer();
			out.push(Std.string(writer()));
		}
		return out.join(",");
	}

	// The loop variable is a new variable in every pass; a write to it does not reach the array.
	static function assignVariable():String {
		var values = [1, 2, 3];
		var out = [];
		for (value in values) {
			value = value * 100;
			out.push(value);
		}
		return out.join(",") + "|" + values.join(",");
	}

	// A local that lives outside the loop keeps the value from the last pass.
	static function outerLocal():String {
		var last = 0;
		var count = 0;
		var name = "none";
		for (value in [4, 5, 6]) {
			last = value;
			count++;
			name = "v" + value;
		}
		return last + "," + count + "," + name;
	}

	static function comprehension():String {
		var values = [1, 2, 3, 4];
		var doubled = [for (value in values) value * 2];
		var kept = [for (value in values) if (value % 2 == 0) value];
		var pairs = [for (a in [1, 2]) for (b in ["x", "y"]) a + b];
		var skipped = [
			for (value in values) {
				if (value == 2) {
					continue;
				}
				value;
			}
		];
		var stopped = [
			for (value in values) {
				if (value == 3) {
					break;
				}
				value;
			}
		];
		var growing = [1, 2];
		var grown = [
			for (value in growing) {
				if (value < 3) {
					growing.push(value + 2);
				}
				value;
			}
		];
		var lazy = [for (value in values)() -> value];
		var forced = [for (thunk in lazy) thunk()];
		return [
			doubled.join(","),
			kept.join(","),
			pairs.join(","),
			skipped.join(","),
			stopped.join(","),
			grown.join(","),
			forced.join(",")
		].join("|");
	}

	static function comprehensionReturn(values:Array<Int>):Array<Int> {
		return [
			for (value in values) {
				if (value == 3) {
					return [-1];
				}
				value;
			}
		];
	}

	static function mapAndFilter():String {
		var values = [1, 2, 3, 4];
		var mapped = values.map(value -> value + 1);
		var filtered = values.filter(value -> value > 2);
		var chained = values.filter(value -> value != 2).map(value -> "n" + value);
		var floats:Array<Float> = values.map(value -> value / 2);
		// The filter condition removes an element while the filter runs.
		var shrinking = [1, 2, 3, 4];
		var odd = shrinking.filter(value -> {
			if (value == 1) {
				shrinking.shift();
			}
			return true;
		});
		return [
			mapped.join(","),
			filtered.join(","),
			chained.join(","),
			floats.join(","),
			odd.join(",")
		].join("|");
	}

	// `var out = [];` and a loop that only pushes one value in each pass: the `map` shape.
	static function collect(values:Array<Int>):String {
		var plain = [];
		for (value in values) {
			plain.push(value * 3);
		}
		// The value reads the result, so each pass must see the earlier passes.
		var sizes = [];
		for (value in values) {
			sizes.push(sizes.length + value);
		}
		// The loop reads the array that it fills.
		var self = [];
		for (value in self) {
			self.push(value);
		}
		var grown = [1, 2];
		var seen = [];
		for (value in grown) {
			seen.push(value < 3 ? grown.push(value + 2) : -value);
		}
		var thunks = [];
		for (value in values) {
			thunks.push(() -> value * 5);
		}
		var called = [];
		for (thunk in thunks) {
			called.push(thunk());
		}
		var caught = "none";
		try {
			var partial = [];
			for (value in values) {
				partial.push(value == 3?throw "stop " + partial.length:value);
			}
			caught = "all " + partial.length;
		} catch (message:String) {
			caught = message;
		}
		return [
			plain.join(","),
			sizes.join(","),
			Std.string(self.length),
			seen.join(","),
			grown.join(","),
			called.join(","),
			caught
		].join("|");
	}

	static function collectReturn(values:Array<Int>):Array<Int> {
		var out = [];
		for (value in values) {
			out.push(value == 3 ? return [-1] : value);
		}
		return out;
	}

	static function strings():String {
		var words:Array<Null<String>> = ["a", null, "c"];
		var out = "";
		for (word in words) {
			out += word + ";";
		}
		var mixed:Array<Dynamic> = [1, "two", 3.5, null, true];
		for (item in mixed) {
			var text:String = Std.string(item);
			out += text + ";";
		}
		return out;
	}

	static function empty():String {
		var none:Array<Int> = [];
		var count = 0;
		for (value in none) {
			count++;
		}
		for (value in [1, 2, 3]) {}
		return count + "," + [for (value in none) value].length;
	}

	static function thrown():String {
		var out = [];
		try {
			for (value in [1, 2, 3]) {
				if (value == 2) {
					throw "stop at " + value;
				}
				out.push(value);
			}
		} catch (message:String) {
			out.push(-1);
			return out.join(",") + "|" + message;
		}
		return "not thrown";
	}

	static function main() {
		var values = [1, 2, 3, 4];
		Sys.println(firstOver(values, 2) + "," + firstOver(values, 9));
		Sys.println(closureReturn(values));
		Sys.println(breakAndContinue(values));
		Sys.println(nestedBreak());
		Sys.println(switchControl(values));
		Sys.println(mutate());
		Sys.println(replaceLocal());
		Sys.println(replaceLocalInClosure());
		Sys.println(readLocalInClosure());
		Sys.println(new Box([1, 2, 3]).replaceField());
		Sys.println(closures());
		Sys.println(assignVariable());
		Sys.println(outerLocal());
		Sys.println(comprehension());
		Sys.println(comprehensionReturn([1, 2]).join(",") + "|" + comprehensionReturn(values).join(","));
		Sys.println(mapAndFilter());
		Sys.println(collect(values));
		Sys.println(collectReturn([1, 2]).join(",") + "|" + collectReturn(values).join(","));
		Sys.println(strings());
		Sys.println(empty());
		Sys.println(thrown());
		// The array expression runs once.
		var sum = 0;
		for (value in make()) {
			sum += value;
		}
		var copies = [for (value in make()) value];
		Sys.println(sum + "," + copies.length + "," + calls);
	}
}
