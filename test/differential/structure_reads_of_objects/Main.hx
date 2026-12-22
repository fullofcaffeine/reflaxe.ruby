// Differential fixture: what a structure field gives when an object of a Haxe class is the value, by the static type of the field and by the
// kind of the member. The compiler reads the field through one of three hxruby helpers (RubyReflectiveFieldSemantics.reader), and all three must
// agree with the interpreter on Haxe values: a variable gives its value, a variable that was never assigned gives null and not a function, a
// method gives a function value that has not run, and a property gives its stored value. Reads are made through a parameter, a nested structure, a
// closure, a compound write and an increment, a type parameter, a Dynamic field, and Reflect. Ruby objects have no interpreter answer;
// test/fixtures/ruby_interop/structure_objects owns them. From haxe_ruby-jlqg.95.
// `untypedWrites` makes each compound write on a Dynamic value. Haxe types `+= "text"` and `??=` there as a plain assignment that reads the
// field again, and the compiler reads all of them as a value (haxe_ruby-jlqg.99). `??=` on a method keeps the method and does not run it.
// `nested` reaches into members of a Dynamic value (haxe_ruby-jlqg.101). A Haxe object, a literal, and a class value give the same results, a
// null member is an error for a write and null for a read, and a method of a Haxe object is not run.
typedef Named = {
	var name:String;
}

typedef Counted = {
	var count:Int;
	var inner:Named;
}

typedef Loose = {
	var name:Dynamic;
}

typedef Generic<T> = {
	var name:T;
}

typedef Greeting = {
	function greet():String;
}

/** Optional fields with the names of methods that every Ruby object has. **/
typedef Universal = {
	var name:String;
	var ?freeze:Bool;
	var ?display:String;
	var ?method:String;
	var ?dup:String;
}

typedef Callback = {
	var name:Int->String;
}

class Person {
	public var name:String;
	public var count:Int = 1;
	public var inner:Named;

	public function new(?name:String) {
		if (name != null) {
			this.name = name;
		}
	}
}

/** Nothing assigns these variables. **/
class Unset {
	public var name:String;
	public var callback:Void->String;
	public var amount:Null<Int>;

	public function new() {}
}

class ReadOnly {
	public var name(default, null):String;
	public final fixed:Int = 3;

	public function new() {
		name = "read only";
	}
}

class Stored {
	@:isVar public var name(get, set):String;

	public function new() {}

	function get_name():String {
		return "from getter";
	}

	function set_name(value:String):String {
		return name = value + " stored";
	}
}

class Greeter {
	public static var name:String = "static name";

	public var greeted = 0;

	public function new() {}

	public function greet():String {
		greeted++;
		return "hello " + greeted;
	}

	public dynamic function answer():String {
		return "first answer";
	}
}

class Holder {
	public var name:Int->String = n -> "called " + n;

	public function new() {}
}

class Counter {
	public var count = 1;
	public var name:String;
	public var amount:Null<Int>;

	public function new() {
		name = "counter";
	}
}

class Node {
	public var name:String = "node";
	public var count = 0;
	public var inner:Node;
	public var items:Array<Int>;
	public var greeted = 0;
	public var missing:Null<String>;

	public function new(inner:Null<Node>) {
		this.inner = inner;
	}

	public function greet():String {
		greeted++;
		return "hello " + name;
	}
}

class Main {
	static function show(value:Dynamic):String {
		return Reflect.isFunction(value) ? "<function>" : Std.string(value);
	}

	static function named(value:Named):String {
		return show(value.name);
	}

	static function loose(value:Loose):String {
		return show(value.name);
	}

	static function generic<T>(value:Generic<T>):T {
		return value.name;
	}

	static function count(value:Counted):String {
		value.count += 4;
		var before = value.count++;
		value.inner.name += "!";
		var later = () -> value.inner.name;
		return before + " " + value.count + " " + later();
	}

	static function untypedWrites(value:Dynamic):String {
		value.count += 4;
		var before = value.count++;
		var after = --value.count;
		value.count *= 2;
		value.name += "!";
		value.name ??= "not used";
		value.amount ??= 3;
		value.amount -= 1;
		return [
			show(before),
			show(after),
			show(value.count),
			show(value.name),
			show(value.amount)
		].join(" ");
	}

	/** Writes, reads, and calls that go through a member of an untyped value. **/
	static function nested(value:Dynamic):String {
		value.inner.name = "a";
		value.inner.name += "b";
		value.inner.name ??= "not used";
		value.inner.count = 1;
		value.inner.count += 4;
		var before = value.inner.count++;
		value.inner.inner.name = "deep";
		value.inner.items = [1, 2];
		value.inner.items[0] = 5;
		value.inner.items[1] += 5;
		value.inner.items[0]++;
		value.inner.items.push(3);
		return [
			value.inner.name,
			show(before),
			show(value.inner.count),
			(cast value.inner : Named)
			.name,
			value.inner.inner.name.toUpperCase(),
			show(value.inner.name.length),
			show(value.inner.items),
			show(value.inner.items[2]),
			show(value.inner.missing),
			value.inner.greet()
		].join(" ");
	}

	static function attempt(label:String, operation:Void->Dynamic):Void {
		Sys.println(label + ": " + (try show(operation()) catch (error:haxe.Exception) "raised"));
	}

	static function nestedCases():Void {
		var node = new Node(new Node(new Node(null)));
		Sys.println("nested object: " + nested(node) + " " + node.inner.count);
		var literal = {inner: {name: "x", inner: {name: "y"}, greet: () -> "hello literal"}};
		Sys.println("nested literal: " + nested(literal) + " " + literal.inner.inner.name);
		Sys.println("nested mixed: " + nested({inner: node}) + " " + node.name);

		var statics:Dynamic = {inner: Greeter};
		statics.inner.name += "!";
		Sys.println("nested class value: " + statics.inner.name + " " + Greeter.name);
		Greeter.name = "static name";

		var empty:Dynamic = new Node(null);
		attempt("nested null read", () -> show(empty.inner));
		attempt("nested null write", () -> empty.inner.name = "lost");
		attempt("nested null add", () -> empty.inner.count += 1);
		attempt("nested missing write", () -> empty.missing.name = "lost");
		attempt("nested null call", () -> empty.inner.greet());

		// The author wrote this local, so it holds a plain read.
		var fh:Dynamic = (node : Dynamic).inner;
		fh.name += "!";
		Sys.println("nested local: " + node.inner.name + " " + show((node : Dynamic).inner.greet) + " ran " + node.inner.greeted);
	}

	static function main() {
		var person = new Person("Ada");
		Sys.println("variable: " + named(person) + " " + loose((person : Dynamic)) + " " + generic(person));
		person.inner = new Person("Eve");
		Sys.println("writes: " + count(person) + " " + person.count + " " + person.inner.name);
		Sys.println("literal: " + named({name: "literal"}) + " " + loose({name: 1}) + " " + show(generic({name: () -> 1})));

		var unset = new Unset();
		var looseUnset:Dynamic = unset;
		Sys.println("unset: " + named(unset) + " " + loose(looseUnset) + " " + generic(unset) + " " + show(looseUnset.name) + " "
			+ show(looseUnset.callback) + " " + show(looseUnset.amount));
		Sys.println("unset reflection: " + show(Reflect.field(unset, "name")) + " " + show(Reflect.getProperty(unset, "callback")) + " "
			+ Reflect.hasField(unset, "name"));
		unset.name = "set";
		Sys.println("set: " + named(unset) + " " + Reflect.field(unset, "name"));

		var fixed = new ReadOnly();
		var readName:{var name(default, null):String;} = fixed;
		var readFixed:{final fixed:Int;} = fixed;
		Sys.println("read only: " + readName.name + " " + readFixed.fixed);

		var stored:Dynamic = new Stored();
		var storedNamed:Named = stored;
		Sys.println("property: "
			+ show(storedNamed.name)
			+ " "
			+ show(Reflect.field(stored, "name"))
			+ " "
			+ Reflect.getProperty(stored, "name"));
		Reflect.setProperty(stored, "name", "value");
		Sys.println("property set: " + storedNamed.name + " " + Reflect.field(stored, "name"));

		var greeter = new Greeter();
		var greeting:Greeting = greeter;
		var method = greeting.greet;
		var untypedGreeting:Dynamic = greeter;
		var asText:{greet:String} = untypedGreeting;
		var asAnything:{greet:Dynamic} = untypedGreeting;
		Sys.println("method: " + [
			show(method),
			show(asText.greet),
			show(asAnything.greet),
			show(untypedGreeting.greet),
			show(Reflect.field(greeter, "greet"))
		].join(" ") + " ran " + greeter.greeted);
		Sys.println("method calls: "
			+ method()
			+ ", "
			+ greeting.greet()
			+ ", "
			+ asAnything.greet()
			+ ", "
			+ Reflect.callMethod(greeter, Reflect.field(greeter, "greet"), []));

		var answering:{answer:Void->String} = untypedGreeting;
		var firstAnswer = answering.answer;
		greeter.answer = () -> "second answer";
		Sys.println("dynamic function: " + firstAnswer() + ", " + answering.answer() + ", " + show(Reflect.field(greeter, "answer")));

		var callback:Callback = new Holder();
		var called = callback.name;
		Sys.println("function variable: " + called(1) + ", " + callback.name(2));

		var absent:Universal = (person : Dynamic);
		Sys.println("absent optional fields: " + absent.freeze + " " + absent.display + " " + absent.method + " " + absent.dup);
		person.name = "not frozen";
		Sys.println(absent.name);

		Sys.println("class value: " + named(Greeter));

		var counted = new Counter();
		Sys.println("untyped writes: " + untypedWrites(counted) + " " + counted.count + " " + counted.name + " " + counted.amount);
		Sys.println("untyped literal writes: " + untypedWrites({count: 1, name: "literal"}));
		untypedGreeting.answer ??= () -> "not used";
		var runs = greeter.greeted;
		untypedGreeting.answer ??= greeter.greet;
		Sys.println("untyped method: " + show(untypedGreeting.answer) + " " + greeter.answer() + " ran " + (greeter.greeted - runs));

		nestedCases();
	}
}
