// Checks a member that is read or called on a value without a static Array or String type.
// The value decides the meaning at run time, not the member name: `length` is a field of a
// structure, a variable of a class instance, the size of an Array, or the length of a String;
// `push` and `indexOf` are a function stored in a structure, a method of a class, or the Haxe
// Array or String method (haxe_ruby-jlqg.37). A local with an inferred type, as in
// `var arr = haxe.Json.parse(...)`, gets a structure type from its later uses and follows the
// same rule (haxe_ruby-jlqg.56). Each case runs in a helper that catches an exception, so one
// failure does not hide the next case.
class Box {
	public var length:Int = 42;
	public var items:Array<Int> = [];

	public function new() {}

	public function push(v:Int):Int {
		items.push(v);
		return 100 + v;
	}

	public function indexOf(v:Int):Int
		return -7;
}

class Main {
	static function t(label:String, f:Void->Dynamic) {
		try {
			Sys.println(label + ": " + Std.string(f()));
		} catch (e:Dynamic) {
			Sys.println(label + ": EXC");
		}
	}

	static function main() {
		// `length` on each kind of value.
		var d:Dynamic = {length: 6, size: 7, keys: 8};
		var a:Dynamic = [1, 2, 3];
		var s:Dynamic = "héllo";
		var b:Dynamic = new Box();
		var n:Dynamic = null;
		var i:Dynamic = 5;
		t("struct.length", () -> d.length);
		t("arr.length", () -> a.length);
		t("str.length", () -> s.length);
		t("box.length", () -> b.length);
		t("null.length", () -> n.length);
		t("int.length", () -> i.length);

		// A class with methods that have Array names keeps its own methods.
		t("box.push", () -> b.push(4));
		t("box.indexOf", () -> b.indexOf(4));

		// A structure that stores functions and values under Array and String names.
		var fs:Dynamic = {
			push: function(x:Int) return x + 1,
			indexOf: function(x:Int) return x * 2,
			length: "len",
			map: 5,
			join: function(sep:String) return "j" + sep,
			charAt: function(i:Int) return "c" + i
		};
		t("fs.push", () -> fs.push(1));
		t("fs.indexOf", () -> fs.indexOf(4));
		t("fs.length", () -> fs.length);
		t("fs.map", () -> fs.map);
		t("fs.join", () -> fs.join("x"));
		t("fs.charAt", () -> fs.charAt(2));
		t("struct.push missing", () -> d.push(1));
		t("struct.missing", () -> d.nope);

		// Array methods keep the Haxe behavior.
		t("arr.push", () -> a.push(4));
		t("arr.indexOf", () -> a.indexOf(2));
		t("arr.indexOf from", () -> a.indexOf(2, 2));
		t("arr.lastIndexOf", () -> a.lastIndexOf(4));
		t("arr.join", () -> a.join("-"));
		t("arr.map", () -> a.map(function(x) return x * 2));
		t("arr.filter", () -> a.filter(function(x) return x > 1));
		t("arr.concat", () -> a.concat([9]));
		t("arr.slice", () -> a.slice(1, 3));
		t("arr.copy", () -> a.copy());
		t("arr.contains", () -> a.contains(3));
		t("arr.remove", () -> a.remove(3));
		t("arr.toString", () -> a.toString());
		t("arr.pop", () -> a.pop());
		t("arr.shift", () -> a.shift());
		t("arr.unshift", () -> {
			a.unshift(0);
			a;
		});
		t("arr.reverse", () -> {
			a.reverse();
			a;
		});
		t("arr.insert", () -> {
			a.insert(1, 5);
			a;
		});
		t("arr.splice", () -> a.splice(0, 1));
		t("arr.sort", () -> {
			a.sort(function(x, y) return x - y);
			a;
		});
		t("arr.resize", () -> {
			a.resize(1);
			a;
		});
		t("arr.missing", () -> a.nope);
		t("arr.size", () -> a.size);
		var nested:Dynamic = [[1, 2], [3]];
		t("nested length", () -> nested[0].length + nested[1].length);
		// Arrays compare by identity; numbers, strings, and null by value.
		t("search array", () -> nested.indexOf([3]));
		t("search itself", () -> nested.indexOf(nested[1]));
		var mixed:Dynamic = [1.0, 2, "x", null];
		t("search float", () -> mixed.indexOf(1));
		t("search null", () -> mixed.indexOf(null));
		t("contains text", () -> mixed.contains("x"));
		t("lastIndexOf from", () -> mixed.lastIndexOf(2, -1));
		t("remove null", () -> mixed.remove(null));

		// String methods.
		t("str.indexOf", () -> s.indexOf("l"));
		t("str.indexOf from", () -> s.indexOf("l", 3));
		t("str.lastIndexOf", () -> s.lastIndexOf("l"));
		t("str.charAt", () -> s.charAt(1));
		t("str.charCodeAt", () -> s.charCodeAt(1));
		t("str.substr", () -> s.substr(1, 2));
		t("str.substring", () -> s.substring(1, 3));
		t("str.split", () -> s.split("l"));
		t("str.toUpperCase", () -> s.toUpperCase());
		t("str.toLowerCase", () -> s.toLowerCase());
		t("str.toString", () -> s.toString());
		t("str.missing", () -> s.nope);
		t("str.size", () -> s.size);

		// A method read as a value stays bound to its receiver.
		var push:Dynamic = a.push;
		t("bound push", () -> {
			push(77);
			a;
		});
		var charAt:Dynamic = s.charAt;
		t("bound charAt", () -> charAt(0));

		// An iterator that an untyped call gives has both members of Iterator.
		var items:Dynamic = (["x", "y"] : Dynamic).iterator();
		t("untyped iterator", () -> [items.hasNext(), items.next(), items.hasNext(), items.next(), items.hasNext()]);
		var entries:Dynamic = ["k" => 1].keyValueIterator();
		t("untyped map entries", () -> [entries.hasNext(), entries.next().value, entries.hasNext()]);

		// Reflect.field reads the same members.
		var typed = [1, 2, 3];
		t("Reflect arr length", () -> Reflect.field(typed, "length"));
		t("Reflect str length", () -> Reflect.field("abc", "length"));
		t("Reflect arr push", () -> Reflect.isFunction(Reflect.field(typed, "push")));
		t("Reflect str charAt", () -> Reflect.isFunction(Reflect.field("abc", "charAt")));
		t("Reflect arr missing", () -> Reflect.field(typed, "nope"));
		t("Reflect call push", () -> Reflect.callMethod(typed, Reflect.field(typed, "push"), [9]));
		t("Reflect property", () -> Reflect.getProperty(typed, "length"));

		// Locals with an inferred structure type that hold an Array, a String, or a structure.
		var arr = haxe.Json.parse("[1,2,3]");
		Sys.println(arr.length);
		arr.push(4);
		Sys.println(arr.indexOf(2));
		Sys.println(arr.length);
		var str = haxe.Json.parse('"hello"');
		Sys.println(str.length);
		Sys.println(str.indexOf("l"));
		var obj = haxe.Json.parse('{"length":9,"items":[1,2],"name":"abc"}');
		Sys.println(obj.length);
		Sys.println(obj.items.length);
		Sys.println(obj.name.length);
		Sys.println(obj.name.charAt(1));
		Sys.println(obj.items.join("+"));
	}
}
