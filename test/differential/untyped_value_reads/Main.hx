// Untyped members where the code needs their value (haxe_ruby-jlqg.103).
//
// The compiler reads such a member with `HXRuby.attribute_field`, which gives
// the value of a Ruby attribute. For the values that Haxe code makes, it must
// give what a plain read gives: a field of a structure, a variable or a method
// of an object, a static member of a class, a member of an Array or a String,
// and null. test/fixtures/ruby_interop/structure_objects checks Ruby objects.
class Item {
	public static var total = 9;

	public var name:String;
	public var count:Int;
	public var flag:Bool;
	public var items:Array<Int>;
	public var inner:Dynamic;
	public var handler:Int->Int;
	public var unset:Null<Int>;

	public function new(name:String, count:Int, ?inner:Dynamic) {
		this.name = name;
		this.count = count;
		this.inner = inner;
		flag = count > 2;
		items = [count, count + 1];
		handler = value -> value * count;
	}

	public function describe():String {
		return name + count;
	}

	public dynamic function replaceable():Int {
		return count;
	}
}

enum Shape {
	Dot;
	Circle(radius:Int);
}

class Main {
	static function structure():Dynamic {
		return {
			name: "structure",
			count: 2,
			flag: false,
			items: [2, 3],
			inner: {name: "inner", count: 7},
			handler: (value:Int) -> value * 2,
			unset: null
		};
	}

	static function object():Dynamic {
		return new Item("object", 3, new Item("inner", 7));
	}

	static function typedReturn(value:Dynamic):Int {
		return value.count;
	}

	static function typedArguments(count:Int, name:String, ...rest:Int):String {
		return name + count + rest.toArray();
	}

	static function operators(label:String, d:Dynamic):Void {
		Sys.println(label + " operators: " + [
			d.count + 1,
			d.count - 1,
			d.count * 2,
			d.inner.count / 2,
			-d.count,
			d.count & 1,
			d.count + d.inner.count
		]);
		Sys.println(label + " comparisons: " + [
			d.count == 2,
			d.count != 2,
			d.count > 2,
			d.count == d.inner.count,
			d.name == label,
			d.unset == null,
			d.missing == null,
			d.count == null,
			d.handler == null,
			!d.flag,
			d.flag || d.count == 2
		]);
		Sys.println(label + " text: " + d.name + ' ${d.count} ' + Std.string(d.items) + d.unset);
		Sys.println(d.name);
	}

	static function conditions(label:String, d:Dynamic):Void {
		var chosen = if (d.flag) "flag" else "no flag";
		var switched = switch (d.count) {
			case 2: "two";
			case 3: "three";
			case _: "other";
		}
		var pair = switch [d.name, d.count] {
			case ["structure", 2]: "first";
			case ["object", 3]: "second";
			case _: "other";
		}
		var array = switch (d.items) {
			case [2, second]: second;
			case _: 0;
		}
		var turns = 0;
		while (d.count > turns) {
			turns++;
		}
		Sys.println([
			label,
			"conditions:",
			chosen,
			switched,
			pair,
			Std.string(array),
			Std.string(turns)
		].join(" "));
	}

	static function types(label:String, d:Dynamic):Void {
		var items:Array<Int> = d.items;
		items[0] = 5;
		var looped = [for (item in (d.items : Array<Int>)) item * 2];
		var name:String = cast d.name;
		var count = 0;
		count = d.count;
		var fields:{count:Int, member:Dynamic} = {count: d.count, member: d.name};
		var lookup = ["a" => 0];
		lookup["a"] = d.count;
		var defaulted:Int = d.unset ?? 4;
		var kept:String = d.name ?? "unused";
		var branch:Int = d.flag ? d.count : d.inner.count;
		Sys.println(label + " types: " + [
			d.items[0],
			looped[0],
			(d.items : Array<Int>)
			.length,
			name.length,
			count,
			typedReturn(d),
			fields.count,
			lookup["a"],
			defaulted,
			branch
		]);
		Sys.println(label + " calls: " + typedArguments(d.count, d.name, d.count, d.inner.count) + " " + fields.member + " " + kept + " "
			+ new Item(d.name, d.count).describe());
		var optional:Dynamic = d.missing?.name;
		Sys.println(label + " library: " + [
			Std.isOfType(d.count, Int),
			(d.name is String),
			Reflect.compare(d.count, d.inner.count) < 0,
			Reflect.field(d.items, "length") == 2,
			Reflect.field(d.inner, "name") == "inner",
			optional == null
		]);
	}

	/** A function is a value of its own, and each place keeps it. **/
	static function functions(label:String, d:Dynamic):Void {
		var typed:Int->Int = d.handler;
		var untyped_:Dynamic = d.handler;
		Sys.println(label + " functions: " + [
			typed(4),
			untyped_(4),
			d.handler(4),
			Lambda.fold([1, 2], (item, sum) -> sum + typed(item), 0)
		]);
		Sys.println(label + " function values: " + [
			Reflect.isFunction(d.handler),
			d.handler == typed,
			d.handler == untyped_,
			d.handler != null,
			Std.isOfType(d.handler, String)
		]);
	}

	static function nullReads():Void {
		var d:Dynamic = {inner: null};
		Sys.println("null: " + (d.inner == null) + " " + (d.missing == null) + " " + d.missing + " " + (d.inner ?? "none"));
		var name:String = d.missing;
		Sys.println(name == null);
	}

	static function main():Void {
		run("structure", structure);
		run("object", object);

		var item:Dynamic = object();
		var described:Void->String = item.describe;
		Sys.println(described() + " " + item.replaceable() + " " + (item.describe != null));
		item.replaceable = () -> 40;
		var replaced:Void->Int = item.replaceable;
		Sys.println(replaced() + 2);

		var statics:Dynamic = Item;
		var total:Int = statics.total;
		Sys.println(total + statics.total);
		Sys.println(statics.total == 9);

		var shapes:Dynamic = {shape: Circle(3), dot: Dot};
		var shape:Shape = shapes.shape;
		Sys.println(switch (shape) {
			case Circle(radius): radius;
			case Dot: 0;
		});
		Sys.println(shapes.dot == Dot);

		var text:Dynamic = {value: "abc"};
		Sys.println(text.value.length + text.value.charCodeAt(0));
		Sys.println(try throw text.value catch (error:String) "caught " + error);
		nullReads();
	}

	static function run(label:String, make:Void->Dynamic):Void {
		operators(label, make());
		conditions(label, make());
		types(label, make());
		functions(label, make());
	}
}
