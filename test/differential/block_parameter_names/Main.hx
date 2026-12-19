// Differential fixture: the Ruby names of block parameters: of Array, Enumerable, and String loops,
// of lambdas, and of the blocks that a Ruby method takes (`@:rubyBlockArg`).
//
// A Ruby block parameter is a new variable of its block, and a lambda is a block, so a parameter
// takes the plain Haxe name again once an earlier block or lambda that had it has ended. It never
// shadows a local that the block can see: a local declared before the block, or the parameter of
// an enclosing block or lambda, keeps the parameter on its `__hx<N>` name
// (`RubyLocalNames.blockParameter` and `blockParameters`). Each case prints the values that a wrong
// name would change. The `block_parameter_names` snapshot pins the names. For beads
// haxe_ruby-xq5l.15 (loops) and haxe_ruby-xq5l.22 (lambdas and Ruby-owned blocks).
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

	/** A method that takes a Ruby block: `block(value)` becomes `yield`, and an inline function becomes a block. **/
	@:rubyBlockArg
	static function twice(value:Int, block:Int->Int):Int {
		return block(block(value));
	}

	// Sibling lambdas with the same parameter name, with and without a default argument: every
	// parameter is `x`.
	static function siblingLambdas():String {
		var inc = (x:Int) -> x + 1;
		var dbl = (x:Int) -> x * 2;
		var withDefault = (x:Int, step:Int = 5) -> x + step;
		var withDefaultToo = (x:Int, step:Int = 7) -> x * step;
		return [inc(1), dbl(2), withDefault(3), withDefault(3, 1), withDefaultToo(2)].join(",");
	}

	// A lambda nested in a lambda with the same parameter name: the inner one must not take `x`,
	// and the outer body reads its own `x` after the inner lambda ran.
	static function nestedLambdas():String {
		var outer = (x:Int) -> {
			var inner = (x:Int) -> x * 10;
			return inner(x + 1) + x;
		};
		var curried = (myValue:Int) -> (my_value:Int) -> myValue * 100 + my_value;
		return outer(2) + "," + curried(3)(4);
	}

	// Lambdas that read and write an outer local with their parameter's Ruby name (`myValue` and
	// `my_value` are both `my_value`). A parameter named `my_value` would read and write itself.
	static function lambdaReadsOuter():String {
		var my_value = 100;
		var sum = (myValue:Int) -> myValue + my_value;
		var add = (myValue:Int) -> my_value += myValue;
		var first = sum(1);
		add(5);
		return "sum" + first + " after" + sum(1) + " outer" + my_value;
	}

	// The same name after an ended lambda: the second parameter is plain again and reads the outer
	// local, which was declared after the first lambda and so has the unique name.
	static function lambdaReadsOuterAfterLambda():String {
		var first = (myValue:Int) -> "first" + myValue;
		var my_value = 1000;
		var second = (myValue:Int) -> myValue + my_value;
		return first(1) + " sum" + second(2);
	}

	// A parameter with the name of an outer local that the method uses after the lambda. The lambda
	// assigns its parameter, and the outer local keeps its value.
	static function lambdaParameterMatchesOuter():String {
		var hit_count = 5;
		var bump = (hitCount:Int) -> {
			hitCount += 1;
			return hitCount * 2;
		};
		var result = bump(3);
		return "hit_count" + hit_count + " result" + result;
	}

	// A lambda stored and called later, after a local with its parameter's name was declared.
	static function storedAndCalledLater():String {
		var base = 1;
		var later = (count:Int) -> count + base;
		var calls:Array<Int->Int> = [later, (count:Int) -> count * 10];
		var count = 50;
		base = 2;
		return [for (call in calls) call(count)].join(",") + " count" + count;
	}

	// Closures made in sibling lambdas capture each lambda's own parameter, and a loop in a lambda
	// reads the lambda parameter that has its variable's Ruby name.
	static function lambdaClosures(a:Array<Int>):String {
		var makeA = (v:Int) -> () -> v;
		var makeB = (v:Int) -> () -> v * 10;
		var made = [makeA(1), makeB(2), makeA(3)];
		var scaled = (itemCount:Int) -> [for (item_count in a) itemCount * 100 + item_count];
		return [for (make in made) make()].join(",") + "|" + scaled(4).join(",");
	}

	// A lambda inside a loop block reads the loop parameter with its own parameter's Ruby name.
	static function lambdaInLoop(a:Array<Int>):String {
		var out = [];
		for (itemCount in a) {
			var pair = (item_count:Int) -> itemCount * 100 + item_count;
			out.push(pair(7));
		}
		var after = (item_count:Int) -> item_count + 1;
		out.push(after(9));
		return out.join(",");
	}

	// Ruby-owned blocks: siblings are `|value|`, a nested block with the same name must not shadow
	// the enclosing one that it reads, and a block reads an outer local with its Ruby name.
	static function ownedBlocks():String {
		var out = [];
		out.push(twice(1, value -> value + 1));
		out.push(twice(2, value -> value * 3));
		out.push(twice(1, value -> twice(value, inner -> inner + value)));
		out.push(twice(2, value -> twice(1, value -> value * 10)));
		var my_value = 1000;
		out.push(twice(3, myValue -> myValue + my_value));
		var lambdaThenBlock = (value:Int) -> twice(value, v -> v + value);
		out.push(lambdaThenBlock(4));
		return out.join(",");
	}

	// A recursive local function whose parameter has the function's Ruby name (`my_value`): the body
	// calls the function, so the parameter must not take `my_value`.
	static function recursiveLocal():String {
		function my_value(myValue:Int):Int {
			return myValue <= 0 ? 0 : myValue + my_value(myValue - 1);
		}
		var after = (myValue:Int) -> myValue * 2;
		return my_value(4) + "," + after(5);
	}

	// Ruby keywords stay renamed (`end_`, `begin_`), and `self` never becomes a parameter name.
	static function keywordNames():String {
		var endPlusOne = (end:Int) -> end + 1;
		var endTimesTwo = (end:Int) -> end * 2;
		var begin = 3;
		var plusBegin = (begin:Int) -> begin + 1;
		var selfLambda = (self:Int) -> self * 3;
		var selfAgain = (self:Int) -> self * 4;
		return [endPlusOne(1), endTimesTwo(2), plusBegin(10), begin, selfLambda(2), selfAgain(2)].join(",");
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
		Sys.println(siblingLambdas());
		Sys.println(nestedLambdas());
		Sys.println(lambdaReadsOuter());
		Sys.println(lambdaReadsOuterAfterLambda());
		Sys.println(lambdaParameterMatchesOuter());
		Sys.println(storedAndCalledLater());
		Sys.println(lambdaClosures(a));
		Sys.println(lambdaInLoop(a));
		Sys.println(ownedBlocks());
		Sys.println(recursiveLocal());
		Sys.println(keywordNames());
	}
}
