// Private methods, the accessor methods of properties, and the private
// writer of a read-only variable, used from every place that Haxe allows: the
// object itself, another instance of the same class, a subclass, a static
// method of the class, an unrelated class with @:access or @:privateAccess,
// an inline method expanded in another class, a method value, and
// reflection. Default output makes all of these public Ruby methods;
// `-D reflaxe_ruby_private_members` makes them protected and lowers the calls
// that Ruby visibility would refuse to `__send__`. Run the lane with and
// without the define: both must match the interpreter.
class Counter {
	// A public reader and a writer that only the class and its subclasses use.
	public var count(default, null):Int = 0;
	// Only the constructor writes a final variable.
	public final id:Int;
	// A public property whose accessors are private methods: Haxe calls them
	// for every read and write of `limit`, also from outside the class.
	@:isVar public var limit(get, set):Int = 10;
	// A public property that has a getter and no physical variable.
	public var label(get, never):String;

	// A private property with private accessors.
	var secret(get, set):Int;
	var hidden:Int = 0;
	var log:Array<String> = [];

	static var created:Int = 0;

	public function new() {
		id = ++created;
	}

	function bump(by:Int):Int {
		count += by;
		log.push("bump " + by);
		return count;
	}

	function sum(...values:Int):Int {
		var total = 0;
		for (value in values) {
			total += value;
		}
		return total;
	}

	function scaled(value:Int, ?factor:Int):Int
		return value * (factor == null ? 3 : factor);

	// A stored function: it keeps its own Ruby shape under the define.
	dynamic function hook(value:Int):Int
		return value + 1;

	function get_limit():Int
		return limit;

	function set_limit(value:Int):Int
		return limit = value < 0 ? 0 : value;

	function get_label():String
		return "counter " + count;

	function get_secret():Int
		return hidden * 2;

	function set_secret(value:Int):Int {
		hidden = value;
		return value;
	}

	// The Haxe runtime calls these by name, so they work while private.
	function toString():String
		return "Counter(" + count + ")";

	function iterator():Iterator<String>
		return log.iterator();

	public function step():Int
		return bump(1);

	// The same class may call another instance's private methods.
	public function stepOther(other:Counter):Int
		return other.bump(10) + other.sum(1, 2, 3);

	public function swapSecret(other:Counter):Void {
		var mine = secret;
		secret = other.secret;
		other.secret = mine;
	}

	public function history():String {
		var parts = [];
		for (entry in this) {
			parts.push(entry);
		}
		return parts.join(",");
	}

	public function bound():Int->Int
		return bump;

	public function deferred():Void->Int
		return () -> bump(1) + hook(1);

	public inline function peek():Int
		return bump(0) + scaled(1);

	public function describe():String
		return "count=" + count + " limit=" + limit + " secret=" + secret + " " + label;

	// A static method is not inside an instance, but Haxe still allows it.
	public static function make(start:Int):Counter {
		var counter = new Counter();
		counter.bump(start);
		counter.count += 1;
		counter.secret = start;
		counter.limit = counter.secret + counter.sum(start, start);
		counter.log.push("made " + counter.scaled(start, 2) + " hook " + counter.hook(start));
		return counter;
	}

	public static function grabber(counter:Counter):Int->Int
		return counter.bump;
}

class Booster extends Counter {
	public function new() {
		super();
	}

	// A private override of a private method.
	override function bump(by:Int):Int
		return super.bump(by * 2);

	// A subclass may call its own inherited private methods and write the
	// read-only variable.
	public function boost():Int {
		count = count + 100;
		limit += 5;
		secret = secret + 1;
		return step() + sum(4, 5) + super.scaled(2);
	}

	// A subclass may also reach a base-typed instance.
	public function poke(other:Counter):Int {
		other.count = other.count + 1000;
		return other.bump(3);
	}
}

@:access(Counter)
class Friend {
	public function new() {}

	public function nudge(counter:Counter):String {
		counter.count = 7;
		counter.secret = 5;
		counter.limit = -4;
		var stepped = counter.bump(1) + counter.sum(10, 20) + counter.scaled(2);
		counter.hook = value -> value * 10;
		return "friend " + stepped + " " + counter.secret + " " + counter.get_secret() + " " + counter.limit;
	}

	public function grab(counter:Counter):Int->Int
		return counter.bump;
}

class Main {
	static function main() {
		var a = new Counter();
		var b = new Counter();
		Sys.println(a.step());
		Sys.println(a.stepOther(b));
		a.swapSecret(b);
		Sys.println(a.describe());
		Sys.println(b.describe());
		Sys.println(a.history());
		Sys.println(a.bound()(4));

		a.limit = 50;
		a.limit -= 60;
		Sys.println(a.limit + " " + a.label + " " + a.count);

		var made = Counter.make(6);
		Sys.println(made.describe());
		Sys.println(made.history());
		Sys.println(Counter.grabber(made)(1));

		var booster = new Booster();
		Sys.println(booster.boost());
		Sys.println(booster.poke(a));
		Sys.println(booster.describe());
		Sys.println(a.describe());
		// The base class calls the subclass's private override on another instance.
		Sys.println(a.stepOther(booster));
		Sys.println(booster.deferred()());

		var friend = new Friend();
		Sys.println(made.id + " " + booster.id + " " + Reflect.field(booster, "id"));
		Sys.println(friend.nudge(b));
		Sys.println(friend.grab(b)(2));
		Sys.println(b.deferred()());

		// An inline method expands to `a.bump(0)` here, outside the class.
		Sys.println(a.peek());
		@:privateAccess {
			Sys.println(a.bump(2) + a.sum(7) + a.scaled(5, 5));
			a.count = 1;
			a.secret = 21;
			Sys.println(a.get_label() + " " + a.secret);
		}

		Sys.println(Std.string(a));
		Sys.println("in text: " + b);

		// Reflection finds private methods and property accessors.
		var method = Reflect.field(a, "bump");
		Sys.println(Reflect.isFunction(method));
		Sys.println(Reflect.callMethod(a, method, [3]));
		Sys.println(Reflect.getProperty(a, "secret"));
		Reflect.setProperty(a, "secret", 8);
		Sys.println(Reflect.getProperty(a, "secret") + " " + Reflect.getProperty(a, "label"));
		Reflect.setProperty(a, "limit", -1);
		Sys.println(Reflect.getProperty(a, "limit"));
		Sys.println(Reflect.getProperty(booster, "secret") + " " + Reflect.callMethod(booster, Reflect.field(booster, "bump"), [1]));
		var dynamicCounter:Dynamic = a;
		Sys.println(dynamicCounter.bump(1));
		Sys.println(dynamicCounter.count);
		dynamicCounter.count = 3;
		Sys.println(a.describe());
		Sys.println(Type.getInstanceFields(Counter).indexOf("bump") != -1);
	}
}
