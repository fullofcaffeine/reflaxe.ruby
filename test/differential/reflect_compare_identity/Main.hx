// `Reflect.compare` gives 0 only for equal values. Two arrays or structures with
// the same contents are not equal, so an `EnumValueMap` must not mix them up.
import haxe.ds.BalancedTree;
import haxe.ds.EnumValueMap;

enum Key {
	Plain;
	Number(n:Int);
	Record(r:{v:Int});
	Items(a:Array<Int>);
	Nested(k:Key);
}

class Box {
	public function new() {}
}

class Main {
	static function same(label:String, a:Dynamic, b:Dynamic):Void
		Sys.println(label + "=" + (Reflect.compare(a, b) == 0));

	static function main() {
		var array = [1];
		var record = {v: 1};
		var number = Number(1);
		var box = new Box();
		same("array contents", [1], [1]);
		same("array", array, array);
		same("structure contents", {v: 1}, {v: 1});
		same("structure", record, record);
		same("enum contents", Number(1), Number(1));
		same("enum", number, number);
		same("enum without arguments", Plain, Plain);
		same("objects", box, new Box());
		same("object", box, box);
		same("strings", "a" + Std.string(1), "a1");
		same("numbers", 1, 1.0);
		same("nulls", null, null);

		var map = new EnumValueMap<Key, String>();
		var key = Record(record);
		map.set(key, "first");
		map.set(Record({v: 1}), "second");
		map.set(Number(1), "one");
		map.set(Number(1), "uno");
		map.set(Items([1]), "items");
		map.set(Nested(Number(2)), "nested");
		Sys.println(Lambda.count(map));
		Sys.println(map.get(key));
		Sys.println(map.get(Record({v: 1})));
		Sys.println(map.get(Number(1)));
		Sys.println(map.get(Items([1])));
		Sys.println(map.get(Nested(Number(2))));

		var tree = new BalancedTree<Array<Int>, Int>();
		tree.set(array, 1);
		Sys.println(tree.get(array) + " " + tree.get([1]));
	}
}
