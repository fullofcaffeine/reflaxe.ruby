// Differential fixture: inline abstract constructors, whose inlined block only copies a value into the abstract's `this` and returns it. The Ruby
// output keeps the value and drops that box: in a variable initializer, in an expression, in a statement whose value nothing uses, at the end of a
// constructor that computes its value, and in an inline operator. This fixture pins evaluation order and single evaluation for each of those
// shapes: arguments with side effects, nested constructors, `@:from` conversions, generic abstracts, constructors that run code before they set
// `this`, constructors in closures, loops and switch arms, and the recursive local function that has the same outline as an identity block.
// From haxe_ruby-xq5l.13.
abstract Status(String) to String {
	public inline function new(value:String) {
		this = value;
	}

	public static inline function named(value:String):Status {
		return new Status(value);
	}

	@:from static inline function fromString(value:String):Status {
		return new Status(value);
	}
}

abstract Wrapped(Status) to Status {
	public inline function new(value:Status) {
		this = value;
	}

	public static inline function of(value:Status):Wrapped {
		return new Wrapped(value);
	}
}

// A constructor that computes its value from its argument.
abstract Twice(String) to String {
	public inline function new(value:String) {
		this = value + value;
	}
}

abstract Meters(Int) from Int to Int {
	public inline function new(value:Int) {
		this = value;
	}

	@:op(A + B) inline function add(other:Meters):Meters {
		return new Meters(this + (other : Int));
	}
}

abstract Box<T>(T) {
	public inline function new(value:T) {
		this = value;
	}

	public inline function get():T {
		return this;
	}
}

// A constructor that runs code before it sets `this`.
abstract Logged(String) to String {
	public inline function new(value:String) {
		Main.record("logged " + value);
		this = value;
	}
}

class Holder {
	public var status:Status;

	public static var shared:Status = Status.named("shared");

	public function new(status:Status) {
		this.status = status;
	}
}

class Main {
	static var log:Array<String> = [];
	static var counter = 0;

	public static function record(entry:String):Void {
		log.push(entry);
	}

	static function next(label:String):String {
		counter++;
		record(label + counter);
		return label + counter;
	}

	static function count():Int {
		counter++;
		record("count" + counter);
		return counter;
	}

	static function text(status:Status):String {
		return status;
	}

	static function pick(flag:Bool):Status {
		return flag ? Status.named(next("pick")) : new Status("fixed");
	}

	static function labels():Array<String> {
		return ["a", "b"];
	}

	static function numbers():Array<Int> {
		return [count(), count()];
	}

	static function flush(label:String):Void {
		Sys.println(label + ": " + log.join(","));
		log = [];
	}

	static function main() {
		// Variable initializers.
		var named:Status = Status.named(next("named"));
		var built:Status = new Status(next("built"));
		var literal:Status = "literal";
		var converted:Status = next("converted");
		var source = next("source");
		var copied:Status = Status.named(source);
		source = "changed";
		Sys.println([text(named), text(built), text(literal), text(converted), text(copied), source].join(" "));
		flush("initializers");

		// Nested constructors run their argument once, innermost first.
		var outer:Wrapped = Wrapped.of(Status.named(next("inner")));
		var direct:Wrapped = new Wrapped(new Status(next("direct")));
		Sys.println(text(outer) + " " + text(direct));
		flush("nested");

		// Constructors inside expressions keep left-to-right order.
		var joined = text(Status.named(next("left"))) + "+" + text(Status.named(next("right")));
		var list:Array<Status> = [Status.named(next("first")), new Status("second"), Status.named(next("third"))];
		var fields = {status: Status.named(next("field")), other: Status.named(next("other"))};
		var holder = new Holder(Status.named(next("holder")));
		holder.status = Status.named(next("assigned"));
		var chosen = counter > 3 ? Status.named(next("then")) : Status.named(next("else"));
		Sys.println(joined + " " + list.join("/") + " " + text(fields.status) + text(fields.other) + " " + text(holder.status) + " " + text(chosen) + " "
			+ text(pick(true)) + " " + text(pick(false)) + " " + text(Holder.shared));
		flush("expressions");

		// Statements whose value nothing uses still evaluate the argument once.
		Status.named(next("statement"));
		new Status(next("bare"));
		new Twice(next("twice statement"));
		Wrapped.of(Status.named(next("nested statement")));
		flush("statements");

		// A constructor that computes its value, an inline operator, and a generic abstract.
		var twice = new Twice(next("t"));
		var sum:Meters = new Meters(count()) + new Meters(count());
		var boxed = new Box([count(), count()]);
		Sys.println((twice : String) + " " + (sum : Int) + " " + boxed.get().join(","));
		flush("computed");

		var logged:Logged = new Logged(next("l"));
		var loggedText = (new Logged(next("m")) : String) + "!";
		Sys.println((logged : String) + " " + loggedText);
		flush("logged");

		// Closures, loops, and switch arms.
		var make = (label:String) -> {
			var made:Status = Status.named(next(label));
			return made;
		};
		var made = [for (label in labels()) text(make(label))];
		Sys.println(made.join(","));
		var collected = [];
		var later:Array<Void->String> = [];
		for (n in numbers()) {
			var looped:Status = Status.named("loop" + n);
			collected.push(text(looped));
			new Twice("x" + n);
			later.push(() -> text(looped) + "/" + (new Twice("y" + n) : String));
		}
		var i = 0;
		while (i < 2) {
			var step:Status = Status.named(next("while"));
			later.push(() -> text(step));
			i++;
		}
		Sys.println(collected.join(","));
		Sys.println([for (f in later) f()].join(","));
		var arm = switch (count()) {
			case 0: Status.named("zero");
			case n if (n > 100): new Status("big");
			case n: Status.named(next("arm" + n));
		};
		Sys.println(text(arm));
		flush("closures and loops");

		// A box around a postfix step or an Array push in a used arm, branch, or block keeps the value Haxe gives them.
		var z = 5;
		var stepped:Meters = switch (count()) {
			case n if (n > 0): new Meters(z++);
			case _: new Meters(0);
		};
		var items = [1];
		var pushed:Meters = switch (count()) {
			case n if (n > 0): new Meters(items.push(n));
			case _: new Meters(-1);
		};
		var branch:Meters = {
			record("branch");
			if (z > 5)
				new Meters(z--)
			else
				new Meters(items.push(0));
		};
		var blockPushed:Meters = {
			record("block push");
			new Meters(items.push(9));
		};
		Sys.println([
			(stepped : Int),
			(pushed : Int),
			(branch : Int),
			(blockPushed : Int),
			z,
			items.length
		].join(" "));
		flush("value tails");

		// A recursive local function has the same outline as an identity block and must keep its name.
		function fact(n:Int):Int {
			return n <= 1 ? 1 : n * fact(n - 1);
		}
		var factorial = fact;
		Sys.println(factorial(5));
		var lastly = {
			var result;
			result = next("block");
			result;
		};
		Sys.println(lastly);
		flush("functions");
		Sys.println("calls " + counter);
	}
}
