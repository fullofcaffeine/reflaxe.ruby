// Differential fixture: how an array or structure `switch` binds the parts it matches. Haxe reads each element or field into a temporary and then
// copies the temporary into the pattern variable; the Ruby output reads the part straight into the pattern variable when that keeps the value the
// same, and drops a read that nothing uses. This fixture pins every shape that rule touches: array patterns of each length (a length that does not
// match falls through), nested arrays, guards that fall back to another arm, structure patterns (whole, partial, nested, with literal fields),
// structure patterns over class instances, or-patterns that bind one name to different parts, a pattern variable that the arm reassigns, closures
// that capture a pattern variable (also inside a loop), patterns inside loops, a switch in value position, and a subject the arm changes.
// From haxe_ruby-xq5l.21.
typedef Point = {x:Int, y:Int};
typedef Line = {from:Point, to:Point};
typedef Named = {name:String, ?tag:String, size:Int};

class Pair {
	public var left:Int;
	public var right:String;

	public function new(left:Int, right:String) {
		this.left = left;
		this.right = right;
	}
}

class Main {
	static function lengths(a:Array<Int>):String {
		return switch (a) {
			case []: "empty";
			case [x]: "one " + x;
			case [x, y]: "two " + x + " " + y;
			case [x, y, z] if (x > 0): "three " + (x + y + z);
			case [_, y, _]: "three middle " + y;
			case _: "other " + a.length;
		}
	}

	static function nested(a:Array<Array<Int>>):String {
		return switch (a) {
			case [[p, q], [r]]: "nested " + p + q + r;
			case [[p], [q, r]] if (p == q): "twin head " + p + r;
			case [[], rest]: "empty head, rest " + rest.length;
			case [first, _]: "first " + first.length;
			case _: "no";
		}
	}

	static function literals(a:Array<Int>):String {
		return switch (a) {
			case [0, y]: "zero then " + y;
			case [x, 0]: "then zero " + x;
			case [1, x] | [x, 1]: "one beside " + x;
			case [x, y] if (x == y): "same " + x;
			case [x, y]: "diff " + (x - y);
			case _: "len " + a.length;
		}
	}

	static function point(p:Point):String {
		return switch (p) {
			case {x: 0, y: 0}: "origin";
			case {x: 0, y: b}: "on y " + b;
			case {x: a, y: 0}: "on x " + a;
			case {x: a, y: b} if (a == b): "diagonal " + a;
			case {x: a, y: b}: "pt " + a + "," + b;
		}
	}

	static function partial(p:Point):String {
		return switch (p) {
			case {y: b} if (b < 0): "below " + b;
			case {x: a}: "x " + a;
		}
	}

	static function line(l:Line):String {
		return switch (l) {
			case {from: {x: 0, y: 0}, to: end}: "from origin to " + end.x + "," + end.y;
			case {from: {x: a}, to: {y: b}} if (a > b): "falling " + a + "," + b;
			case {from: start, to: {x: a, y: b}}: "line " + start.x + " to " + a + "," + b;
		}
	}

	static function named(n:Named):String {
		return switch (n) {
			case {name: "", size: size}: "anonymous " + size;
			case {name: name, tag: null}: "untagged " + name;
			case {name: name, tag: tag, size: size}: name + "#" + tag + ":" + size;
		}
	}

	static function pair(p:Pair):String {
		return switch (p) {
			case {left: 0, right: right}: "zero " + right;
			case {left: left, right: "r"}: "r " + left;
			case {left: left, right: right}: left + right;
		}
	}

	static function either(p:Point):String {
		return switch (p) {
			case {x: 1, y: v}
				| {x: v, y: 1}: "beside one " + v;
			case _: "neither";
		}
	}

	static function mixed(a:Array<Point>):String {
		return switch (a) {
			case [{x: a, y: b}, {x: c}]: "points " + a + b + c;
			case [{x: a}]: "single " + a;
			case _: "many";
		}
	}

	static function reassigned(a:Array<Int>, p:Point):Int {
		var total = 0;
		switch (a) {
			case [x, y]:
				x = x * 10;
				y += 1;
				total += x + y;
			case [x, y, z]:
				var first = x;
				x = 0;
				total += first + x + y + z;
			default:
				total = -1;
		}
		switch (p) {
			case {x: a, y: b}:
				a++;
				b = b - a;
				total += a * 100 + b;
		}
		return total;
	}

	// The arm reassigns the switched variable after binding; the pattern variables keep the old parts.
	static function subjectChanged(a:Array<Int>, p:Point):String {
		var out = "";
		switch (a) {
			case [x, y]:
				a = [y, x];
				out += "was " + x + "," + y + " now " + a.join(",");
			default:
				out += "unchanged";
		}
		switch (p) {
			case {x: x, y: y}:
				p = {x: y, y: x};
				out += "; was " + x + "," + y + " now " + p.x + "," + p.y;
		}
		return out;
	}

	static function makeArray(n:Int):Array<Int> {
		return [for (i in 0...n) i + 1];
	}

	static function makePoint(n:Int):Point {
		return {x: n, y: n * 2};
	}

	static function main() {
		var arrays = [[], [5], [1, 2], [3, 4, 5], [-1, 6, 7], [1, 2, 3, 4]];
		for (a in arrays) {
			Sys.println(lengths(a));
		}
		for (a in [
			[[1, 2], [3]],
			[[4], [4, 5]],
			[[4], [6, 5]],
			[[], [9, 9]],
			[[7, 7, 7], []],
			[[1]]
		]) {
			Sys.println(nested(a));
		}
		for (a in [[0, 5], [6, 0], [1, 8], [9, 1], [4, 4], [8, 3], [1, 2, 3]]) {
			Sys.println(literals(a));
		}
		for (p in [{x: 0, y: 0}, {x: 0, y: 3}, {x: 4, y: 0}, {x: 5, y: 5}, {x: 6, y: 7}]) {
			Sys.println(point(p));
		}
		Sys.println(partial({x: 1, y: -2}));
		Sys.println(partial({x: 1, y: 2}));
		Sys.println(line({from: {x: 0, y: 0}, to: {x: 3, y: 4}}));
		Sys.println(line({from: {x: 5, y: 1}, to: {x: 2, y: 3}}));
		Sys.println(line({from: {x: 1, y: 1}, to: {x: 2, y: 3}}));
		Sys.println(named({name: "", size: 3}));
		Sys.println(named({name: "a", size: 1}));
		Sys.println(named({name: "b", tag: "t", size: 2}));
		Sys.println(pair(new Pair(0, "z")));
		Sys.println(pair(new Pair(2, "r")));
		Sys.println(pair(new Pair(3, "s")));
		for (p in [{x: 1, y: 4}, {x: 5, y: 1}, {x: 1, y: 1}, {x: 2, y: 2}]) {
			Sys.println(either(p));
		}
		Sys.println(mixed([{x: 1, y: 2}, {x: 3, y: 4}]));
		Sys.println(mixed([{x: 5, y: 6}]));
		Sys.println(mixed([]));
		Sys.println(reassigned([1, 2], {x: 3, y: 4}));
		Sys.println(reassigned([1, 2, 3], {x: 0, y: 0}));
		Sys.println(reassigned([], {x: 1, y: 1}));
		Sys.println(subjectChanged([1, 2], {x: 3, y: 4}));
		Sys.println(subjectChanged([1], {x: 5, y: 6}));

		// Closures created in case arms capture the pattern variables of their own pass.
		var getters:Array<Void->String> = [];
		for (a in arrays) {
			switch (a) {
				case [x]:
					getters.push(() -> "captured one " + x);
				case [x, y]:
					getters.push(() -> "captured two " + x + "," + y);
				default:
			}
		}
		for (n in makeArray(3)) {
			switch (makePoint(n)) {
				case {x: a, y: b}:
					getters.push(() -> "captured point " + a + "," + b);
			}
		}
		for (g in getters) {
			Sys.println(g());
		}
		var counter = switch (makeArray(2)) {
			case [x, y]:
				var count = x;
				() -> {
					count += y;
					count;
				}
			default:
				() -> 0;
		};
		Sys.println(counter());
		Sys.println(counter());

		// Patterns inside a while loop bind a fresh value on every pass, also for the closures they create.
		var i = 0;
		var seen = [];
		var later:Array<Void->String> = [];
		while (i < 4) {
			switch (makeArray(i)) {
				case [x, y]:
					seen.push("pair " + x + y);
					later.push(() -> "later pair " + x + y);
				case [x]:
					seen.push("single " + x);
				case _:
					seen.push("len " + i);
			}
			switch (makePoint(i)) {
				case {x: a, y: b} if (a > 1):
					later.push(() -> "later point " + a + "," + b);
				case _:
			}
			i++;
		}
		Sys.println(seen.join(";"));
		for (g in later) {
			Sys.println(g());
		}

		// Switches in value position: argument, binary operand, and variable initializers.
		Sys.println("value " + switch (makeArray(3)) {
			case [_, y, _]: y;
			default: -1;
		});
		var sum = (switch (makePoint(4)) {
			case {x: a, y: b}: a + b;
		}) + 10;
		Sys.println(sum);
		var label = switch (makeArray(2)) {
			case [1, _]: "starts with one";
			case _: "does not";
		};
		Sys.println(label);

		// The outer variable keeps its value after an arm binds a pattern variable of the same name.
		var x = 99;
		switch (makeArray(1)) {
			case [x]:
				Sys.println("inner x " + x);
			default:
		}
		switch (makePoint(7)) {
			case {x: x}:
				Sys.println("inner field x " + x);
		}
		Sys.println("outer x " + x);
	}
}
