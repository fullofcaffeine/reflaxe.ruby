// Differential fixture: inline abstract methods, whose inlined block binds the receiver to the abstract's `this` before the method body runs
// (`{ var this1 = list(); this1.length; }`). The Ruby output puts the receiver back in place of that box when it still runs once and at the
// same point: when the method reads `this` as its first step, when the receiver is a local that the steps before the read do not write, and
// through the arguments that the method binds after the receiver. This fixture pins evaluation order and single evaluation for those shapes
// and for the ones that keep the box: a method that reads `this` twice, after an argument, after a call, in a loop, or in a function; receivers
// that are calls, fields, and captured or reassigned locals; nested inline calls; and receivers in value tails, statements, loops, and closures.
// From haxe_ruby-xq5l.24.
abstract Meters(Int) from Int to Int {
	public inline function new(value:Int) {
		this = value;
	}

	@:op(A + B) inline function add(other:Meters):Meters {
		return new Meters(this + (other : Int));
	}

	public inline function twice():Int {
		return this + this;
	}

	public inline function plus(n:Int):Int {
		return this + n;
	}

	public inline function plusFirst(n:Int):Int {
		return n + this;
	}

	public inline function scaled(n:Int):Int {
		var product = this * n;
		return product + product;
	}

	public inline function logged(label:String):Int {
		Main.record(label);
		return this;
	}

	public inline function isPositive():Bool {
		return this > 0 && Main.flag("positive");
	}
}

abstract Log(Array<String>) {
	public inline function new() {
		this = [];
	}

	public inline function add(entry:String):Int {
		return this.push(entry);
	}

	public inline function size():Int {
		return this.length;
	}

	public inline function first():String {
		return this[0];
	}

	public inline function at(index:Int):String {
		return this[index];
	}

	public inline function joined():String {
		var parts = [];
		for (entry in this) {
			parts.push(entry);
		}
		return parts.join("+");
	}

	public inline function sizeLater():Void->Int {
		return () -> this.length;
	}

	public inline function entries():Array<String> {
		return this;
	}
}

class Holder {
	public var meters:Meters;

	public function new(value:Int) {
		meters = value;
	}
}

class Main {
	static var log:Array<String> = [];
	static var counter = 0;
	static var holder = new Holder(100);

	public static function record(entry:String):Void {
		log.push(entry);
	}

	public static function flag(label:String):Bool {
		record(label);
		return true;
	}

	static function count():Int {
		counter++;
		record("count " + counter);
		return counter;
	}

	static function meters(label:String):Meters {
		record(label);
		return count();
	}

	static function logs(label:String):Log {
		record(label);
		var made = new Log();
		made.add(label);
		return made;
	}

	static function bumpHolder():Int {
		record("bump");
		holder.meters = 1000;
		return 1;
	}

	static function names():Map<String, Int> {
		record("names");
		return ["a" => 1, "b" => 2];
	}

	static function flush(label:String):Void {
		Sys.println(label + ": " + log.join(","));
		log = [];
	}

	static function sum(...values:Int):Int {
		var total = 0;
		for (value in values) {
			total += value;
		}
		return total;
	}

	static function main() {
		// The method reads `this` as its first step: the receiver call runs once, where it ran.
		var size = logs("size").size();
		var added = logs("added").add("x");
		var found = names().get("b");
		var first = logs("first").first();
		Sys.println([size, added, found].join(" ") + " " + first);
		flush("first step");

		// The receiver runs before the arguments that the method binds after it.
		var plus = meters("plus receiver").plus(count());
		var sumOp:Meters = meters("left") + meters("right");
		var scaled = meters("scaled receiver").scaled(count());
		var at = logs("at receiver").at(count() - 3);
		Sys.println([plus, (sumOp : Int), scaled].join(" ") + " " + at);
		flush("arguments");

		// Boxes that stay: `this` read twice, after an argument, after a call, and in a loop or a function.
		var twice = meters("twice").twice();
		var plusFirst = meters("plus first receiver").plusFirst(count());
		var logged = meters("logged receiver").logged("logged body");
		var joined = logs("joined").joined();
		var later = logs("later").sizeLater();
		record("before later");
		Sys.println([twice, plusFirst, logged, later()].join(" ") + " " + joined);
		flush("kept");

		// `this` read in the left operand of `&&`, and the right operand that may not run.
		var positive = meters("positive receiver").isPositive();
		Sys.println(positive);
		flush("short circuit");

		// A field receiver read before an argument that changes the field.
		holder.meters = 10;
		var fieldPlus = holder.meters.plus(bumpHolder());
		Sys.println(fieldPlus + " " + (holder.meters : Int));
		flush("field receiver");

		// A local receiver that the argument reassigns, and one that a closure reassigns.
		var local:Meters = 5;
		var reassigned = local.plus(local = 7);
		var captured:Meters = 20;
		var setCaptured = () -> {
			captured = 30;
			return 1;
		};
		var capturedPlus = captured.plus(setCaptured());
		Sys.println([reassigned, (local : Int), capturedPlus, (captured : Int)].join(" "));
		flush("local receivers");

		// Nested inline calls: each receiver runs once, outer receiver first.
		var nested = meters("outer").plus(meters("inner").plus(count()));
		var chained = logs("chain").entries().length;
		var nestedLog = logs("outer log").add(logs("inner log").first());
		Sys.println([nested, chained, nestedLog].join(" "));
		flush("nested");

		// Receivers in value tails: a push that gives a used block, `if`, or `switch` its value keeps its value.
		var tail = {
			record("tail block");
			logs("tail").add("y");
		};
		var branch = if (counter > 0) logs("branch").add("z") else -1;
		var arm = switch (counter % 2) {
			case 0: logs("even").add("e");
			case _: logs("odd").add("o");
		};
		Sys.println([tail, branch, arm].join(" "));
		flush("value tails");

		// A receiver in a statement whose value nothing uses.
		logs("statement").add("s");
		names().get("a");
		flush("statements");

		// Receivers in loops and closures run once per pass or per call.
		var total = 0;
		var steps = [0, 1, 2];
		for (i in steps) {
			total += meters("loop " + i).plus(i);
		}
		for (i in 0...counter) {
			if (i > 1) {
				break;
			}
			total += logs("range " + i).add("r");
		}
		var pass = 0;
		while (logs("cond " + pass).size() > 0 && pass < 2) {
			pass++;
		}
		var closure = () -> logs("closure").add("c");
		Sys.println([total, pass, closure(), closure()].join(" "));
		flush("loops and closures");

		// A rest argument read one element at a time.
		Sys.println(sum(1, 2, 3));
	}
}
