// Differential fixture: the Ruby names of the block parameters of Array, Enumerable, and String
// loops.
//
// A Ruby block parameter is a new variable of its block, so the parameter of a loop block takes
// the plain Haxe name again once an earlier block that had it has ended. It never shadows a local
// that the block can see: a local declared before the loop, or the parameter of an enclosing
// block, keeps the parameter on its `__hx<N>` name (`RubyLocalNames.blockParameter`). Each case
// prints the values that a wrong name would change. The `block_parameter_names` snapshot pins the
// names. For bead haxe_ruby-xq5l.15.
class Main {
	// Two sibling loops with the same variable name: both parameters are `x`.
	static function siblings(a:Array<Int>, b:Array<Int>):String {
		var out = [];
		for (x in a)
			out.push("a" + x);
		for (x in b)
			out.push("b" + x);
		return out.join(",");
	}

	// Nested loops with the same name: the inner parameter must not shadow the outer one, which
	// the outer body reads after the inner loop.
	static function nested(a:Array<Int>, b:Array<Int>):String {
		var out = [];
		for (x in a) {
			for (x in b)
				out.push("inner" + x);
			out.push("outer" + x);
		}
		for (x in b)
			out.push("after" + x);
		return out.join(",");
	}

	// Haxe `myValue` and `my_value` are two locals with one Ruby name. A block that reads or
	// writes the outer `my_value` must not call its parameter `my_value`, or it would read and
	// write its own parameter instead.
	static function readsOuter(a:Array<Int>):String {
		var out = [];
		var my_value = 100;
		for (myValue in a)
			out.push("sum" + (myValue + my_value));
		for (myValue in a)
			my_value += myValue;
		out.push("outer" + my_value);
		return out.join(",");
	}

	// The same name after an ended block: the parameter is plain again, and the outer local, made
	// after the first block, has the unique name.
	static function readsOuterAfterBlock(a:Array<Int>):String {
		var out = [];
		for (myValue in a)
			out.push("first" + myValue);
		var my_value = 1000;
		for (myValue in a)
			out.push("sum" + (myValue + my_value));
		return out.join(",");
	}

	// The outer local keeps its value after a loop whose variable has its Ruby name.
	static function usedAfter(a:Array<Int>):String {
		var hit_count = 5;
		var seen = 0;
		for (hitCount in a)
			seen += hitCount;
		return "hit_count" + hit_count + " seen" + seen;
	}

	// Nested loops whose variables share a Ruby name: the inner block reads the outer parameter.
	static function nestedReadsOuter(a:Array<Int>, b:Array<Int>):String {
		var out = [];
		for (itemCount in a) {
			for (item_count in b)
				out.push("pair" + (itemCount * 100 + item_count));
		}
		return out.join(",");
	}

	// A local declared after the loops has the same name as their parameters.
	static function localAfter(a:Array<Int>):String {
		var out = [];
		for (item in a)
			out.push("first" + item);
		for (item in a)
			out.push("second" + item);
		var item = 7;
		out.push("local" + item);
		return out.join(",");
	}

	// Closures in two sibling blocks capture each block's own parameter.
	static function closures(a:Array<Int>, b:Array<Int>):String {
		var makers:Array<Void->Int> = [];
		for (v in a)
			makers.push(() -> v);
		for (v in b)
			makers.push(() -> v * 10);
		var doubled = [for (v in a) v * 2];
		var tripled = [for (v in a)() -> v * 3];
		return [for (make in makers) make()].join(",") + "|" + doubled.join(",") + "|" + [for (make in tripled) make()].join(",");
	}

	// String loops: sibling `each_char` blocks reuse `char`, `c`, and `i`.
	static function characters(text:String):String {
		var count = 0;
		for (i in 0...text.length)
			if (text.charAt(i) == "a")
				count++;
		for (i in 0...text.length)
			if (text.charAt(i) == "b")
				count += 10;
		for (i in 0...text.length) {
			var c = text.charAt(i);
			if (c == "a")
				count += i * 100;
		}
		for (i in 0...text.length) {
			var c = text.charAt(i);
			if (c == "b")
				count += i * 1000;
		}
		var c = "z";
		return count + c;
	}

	static function main() {
		var a = [1, 2, 3];
		var b = [10, 20];
		Sys.println(siblings(a, b));
		Sys.println(nested(a, b));
		Sys.println(readsOuter(a));
		Sys.println(readsOuterAfterBlock(a));
		Sys.println(usedAfter(a));
		Sys.println(nestedReadsOuter(a, b));
		Sys.println(localAfter(a));
		Sys.println(closures(a, b));
		Sys.println(characters("abcab"));
	}
}
