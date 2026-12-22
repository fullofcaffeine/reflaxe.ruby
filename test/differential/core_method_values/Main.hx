// Method values and structural calls of core String and Array members (bead haxe_ruby-jlqg.90).
// A method value used to take the Ruby method of the snake_case name (`s.method(:char_at)`), which
// String and Array do not define, so taking it raised NameError, or it took a Ruby method that
// means something else (`a.method(:push)` gives the Array, not its length). It now uses the
// lowering of the call: a Ruby method bound to the receiver when the call is one
// (`s.method(:upcase)`), else a lambda around the call with the receiver evaluated once, when the
// value is taken. Each value here is taken, the receiver variable is then reassigned, and the value
// is called later, also as a callback. A structure that a String or an Array can satisfy
// (`{function toString():String;}`) and an untyped value read their members through the value.
// A null receiver fails, when the value is taken or when it is called; the fixture prints only
// that it failed, because the message text belongs to each target.
typedef Textual = {
	function toString():String;
}

typedef Searchable = {
	var length(default, null):Int;
	function indexOf(text:String, ?start:Int):Int;
	function charAt(index:Int):String;
}

typedef Pushable = {
	function push(x:Int):Int;
}

class Box {
	public function new() {}

	public function toString():String
		return "box";
}

class Main {
	static var calls = 0;

	static function make<T>(value:Null<T>):Null<T>
		return value;

	static function counted(text:String):String {
		calls++;
		return text;
	}

	static function countedArray(items:Array<Int>):Array<Int> {
		calls++;
		return items;
	}

	static function apply<T, R>(f:T->R, value:T):R
		return f(value);

	static function fails(label:String, run:Void->Dynamic):Void {
		try {
			Sys.println(label + " gave " + Std.string(run()));
		} catch (e:Dynamic) {
			Sys.println(label + " failed");
		}
	}

	static function main() {
		stringValues();
		arrayValues();
		arrayMutators();
		callbacks();
		loops();
		structures();
		untypedValues();
		statics();
		equality();
		nulls();
	}

	static function stringValues() {
		var s = "héllo";
		var upper = s.toUpperCase;
		var lower = s.toLowerCase;
		var charAt = s.charAt;
		var charCodeAt = s.charCodeAt;
		var indexOf = s.indexOf;
		var lastIndexOf = s.lastIndexOf;
		var split = s.split;
		var substr = s.substr;
		var substring = s.substring;
		var text = s.toString;
		s = "other";
		Sys.println(upper() + " " + lower() + " " + text());
		Sys.println(charAt(1) + " " + charAt(9) + "|" + charAt(-1) + "|");
		Sys.println(charCodeAt(1) + " " + charCodeAt(0) + " " + charCodeAt(9));
		Sys.println(indexOf("l") + " " + indexOf("l", 3) + " " + indexOf("z") + " " + indexOf(""));
		Sys.println(lastIndexOf("l") + " " + lastIndexOf("l", 2) + " " + lastIndexOf("h"));
		Sys.println(split("l"));
		Sys.println(split(""));
		Sys.println(substr(1) + " " + substr(1, 2) + " " + substr(-2) + " " + substr(1, -1));
		Sys.println(substring(1) + " " + substring(1, 3) + " " + substring(3, 1));
		Sys.println(s);
		calls = 0;
		var once = counted("abc").charAt;
		Sys.println(once(0) + once(1) + once(2) + " calls=" + calls);
		var literal = "xyz".toUpperCase;
		Sys.println(literal());
	}

	static function arrayValues() {
		var a = [3, 1, 2];
		var original = a;
		var join = a.join;
		var indexOf = a.indexOf;
		var lastIndexOf = a.lastIndexOf;
		var contains = a.contains;
		var map = a.map;
		var filter = a.filter;
		var text = a.toString;
		var copy = a.copy;
		var concat = a.concat;
		var slice = a.slice;
		// Iterator structure types: the interpreter returns a structure for ArrayIterator, and Haxe
		// inlines the fields of ArrayKeyValueIterator into a loop over its own class type.
		var iterator:Void->Iterator<Int> = a.iterator;
		var keyValueIterator:Void->KeyValueIterator<Int, Int> = a.keyValueIterator;
		a = [9];
		Sys.println(join("-") + " " + text());
		Sys.println(indexOf(1) + " " + indexOf(3, 1) + " " + indexOf(7) + " " + lastIndexOf(2) + " " + lastIndexOf(3, -2));
		Sys.println(contains(2) + " " + contains(9));
		Sys.println(map(x -> x * 10));
		Sys.println(filter(x -> x > 1));
		var copied = copy();
		copied.push(4);
		Sys.println(copied + " " + original + " " + (copied != original));
		Sys.println(concat([5, 6]) + " " + original);
		Sys.println(slice(1) + " " + slice(0, 2) + " " + slice(-1));
		var items = iterator();
		var seen = [];
		while (items.hasNext())
			seen.push(items.next());
		Sys.println(seen);
		for (entry in keyValueIterator())
			Sys.println(entry.key + "=" + entry.value);
		Sys.println(a);
		var floats = [1.5, 2.0];
		var hasFloat = floats.contains;
		Sys.println(hasFloat(2.0) + " " + hasFloat(2.5));
		var boxes = [new Box()];
		var boxText = boxes.toString;
		var boxJoin = boxes.join;
		Sys.println(boxText() + " " + boxJoin(","));
		calls = 0;
		var once = countedArray([1, 2]).copy;
		Sys.println(once().length + once().length + " calls=" + calls);
	}

	static function arrayMutators() {
		var a = [3, 1, 2];
		var original = a;
		var push = a.push;
		var pop = a.pop;
		var shift = a.shift;
		var unshift = a.unshift;
		var insert = a.insert;
		var remove = a.remove;
		var reverse = a.reverse;
		var sort = a.sort;
		var splice = a.splice;
		var resize = a.resize;
		a = [];
		Sys.println(push(4) + " " + push(5) + " " + original);
		Sys.println(pop() + " " + shift() + " " + original);
		unshift(0);
		insert(1, 7);
		insert(-1, 8);
		Sys.println(original);
		Sys.println(remove(7) + " " + remove(42) + " " + original);
		reverse();
		Sys.println(original);
		sort((x, y) -> x - y);
		Sys.println(original);
		Sys.println(splice(1, 2) + " " + original);
		resize(4);
		Sys.println(original + " " + original.length);
		resize(1);
		Sys.println(original + " " + a);
	}

	static function callbacks() {
		var word = "hello";
		Sys.println([0, 1, 4].map(word.charAt));
		Sys.println(["l", "e"].map(word.split));
		var thunks:Array<Void->String> = [word.toUpperCase, word.toLowerCase, word.toString];
		Sys.println([for (f in thunks) f()]);
		var target = [1];
		Sys.println([2, 3].map(target.push) + " " + target);
		var pool = [1, 2, 3];
		Sys.println([2, 5].map(pool.contains) + " " + [3, 9].filter(pool.contains));
		Sys.println([72, 105].map(String.fromCharCode).join(""));
		var stored:Int->String = word.charAt;
		Sys.println(apply(stored, 1));
		var loose:Dynamic = word.substr;
		Sys.println(loose(1, 3));
	}

	static function loops() {
		var upper:Array<Void->String> = [];
		var chars:Array<Int->String> = [];
		var pushes:Array<Int->Int> = [];
		for (w in ["ab", "cd"]) {
			upper.push(w.toUpperCase);
			chars.push(w.charAt);
		}
		var i = 0;
		var current = "";
		var list = [0];
		while (i < 3) {
			current = "w" + i;
			chars.push(current.charAt);
			list = [i];
			pushes.push(list.push);
			i++;
		}
		Sys.println([for (f in upper) f()]);
		Sys.println([for (f in chars) f(1)]);
		Sys.println([for (f in pushes) f(9)]);
	}

	static function structures() {
		var texts:Array<Textual> = ["text", [1, 2], new Box(), {toString: () -> "anonymous"}];
		for (t in texts) {
			var value = t.toString;
			Sys.println(t.toString() + " " + value());
		}
		var search:Searchable = "banana";
		Sys.println(search.length + " " + search.indexOf("an") + " " + search.indexOf("an", 2) + " " + search.charAt(1));
		var charAt = search.charAt;
		Sys.println(charAt(2));
		var list = [1, 2];
		var pushable:Pushable = list;
		Sys.println(pushable.push(3) + " " + list);
		var push = pushable.push;
		Sys.println(push(4) + " " + list);
	}

	static function untypedValues() {
		var values:Array<Dynamic> = ["text", [1, 2], new Box(), {toString: () -> "anonymous"}];
		for (value in values) {
			var d:Dynamic = value;
			var text:Dynamic = d.toString;
			Sys.println(text());
		}
		var s:Dynamic = "dynamic";
		var charAt:Dynamic = s.charAt;
		Sys.println(charAt(1));
		var list:Dynamic = [1];
		var push:Dynamic = list.push;
		Sys.println(push(2) + " " + list);
	}

	static function statics() {
		var fromCharCode = String.fromCharCode;
		Sys.println(fromCharCode(65) + fromCharCode(233));
		var field = Reflect.field;
		var hasField = Reflect.hasField;
		var isObject = Reflect.isObject;
		var copy = Reflect.copy;
		var point = {x: 1};
		Sys.println(field(point, "x") + " " + hasField(point, "x") + " " + hasField(point, "y") + " " + isObject(point) + " " + isObject(1));
		var copied = copy(point);
		copied.x = 2;
		Sys.println(point.x + " " + copied.x);
	}

	// Two method values of one member of one receiver are equal for Reflect.compareMethods, as a
	// Ruby Method is; the lambda of a member without such a Ruby method keeps its receiver and member.
	static function equality() {
		var a = [1];
		var b = [1];
		var kept = a.push;
		Sys.println(Reflect.compareMethods(a.push, a.push) + " " + Reflect.compareMethods(a.push, kept) + " " + Reflect.compareMethods(a.push, b.push) + " "
			+ Reflect.compareMethods(a.push, a.insert) + " " + Reflect.compareMethods(a.push, a.pop));
		var s = "text";
		Sys.println(Reflect.compareMethods(s.charAt, s.charAt) + " " + Reflect.compareMethods(s.charAt, s.charCodeAt) + " "
			+ Reflect.compareMethods(s.toUpperCase, s.toUpperCase));
		Sys.println(Reflect.compareMethods(String.fromCharCode, String.fromCharCode)
			+ " "
			+ Reflect.compareMethods(Reflect.field, Reflect.field)
			+ " "
			+ Reflect.compareMethods(Reflect.field, Reflect.hasField));
		Sys.println(Reflect.isFunction(a.push) + " " + Reflect.isFunction(s.charAt) + " " + Reflect.isFunction(String.fromCharCode));
	}

	static function nulls() {
		var missing:String = make(null);
		var none:Array<Int> = make(null);
		fails("null upper", () -> {
			var f = missing.toUpperCase;
			return f();
		});
		fails("null toString", () -> {
			var f = missing.toString;
			return f();
		});
		fails("null push", () -> {
			var f = none.push;
			return f(1);
		});
		fails("null indexOf", () -> {
			var f = none.indexOf;
			return f(1);
		});
		fails("null join", () -> {
			var f = none.join;
			return f(",");
		});
		var nothing:Textual = make(null);
		fails("null structure call", () -> nothing.toString());
		fails("null structure value", () -> {
			var f = nothing.toString;
			return f();
		});
		var d:Dynamic = null;
		fails("null untyped value", () -> {
			var f = d.toString;
			return f();
		});
		fails("present", () -> {
			var f = make("present").toUpperCase;
			return f();
		});
	}
}
