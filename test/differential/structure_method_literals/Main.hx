// Checks a structure type that declares methods (`function run(x:Int):Int;`) when its value is an
// object literal (haxe_ruby-jlqg.60). The literal is a Ruby Hash without a method of that name. The
// most frequent case is an iterator: `{hasNext: ..., next: ...}` is an `Iterator<T>`, and a `for`
// loop calls its methods. The same calls must still reach an object of a class, and a field named
// like a Ruby Hash method (`size`, `delete`) must reach the function of the literal.
typedef Runner = {
	function run(x:Int):Int;
}

typedef Store = {
	var name:String;
	function get(key:String):Null<String>;
	function delete(key:String):Bool;
	function size():Int;
	@:optional function closeAll():String;
}

class Doubler {
	public function new() {}

	public function run(x:Int):Int
		return x * 2;
}

class Main {
	static function t(label:String, f:() -> Dynamic) {
		try {
			Sys.println(label + ": " + Std.string(f()));
		} catch (e:Dynamic) {
			Sys.println(label + ": EXC");
		}
	}

	static function countTo(n:Int):Iterator<Int> {
		var i = 0;
		return {hasNext: () -> i < n, next: () -> i++};
	}

	static function range(n:Int):Iterable<Int>
		return {iterator: () -> countTo(n)};

	static function sum(values:Iterator<Int>):Int {
		var total = 0;
		for (value in values)
			total += value;
		return total;
	}

	static function sumAll(values:Iterable<Int>):Int {
		var total = 0;
		for (value in values) {
			if (value == 1)
				continue;
			total += value;
		}
		return total;
	}

	static function collect<T>(values:Iterator<T>):Array<T>
		return [for (value in values) value];

	static function byHand(values:Iterator<Int>):Int {
		var total = 0;
		while (values.hasNext())
			total += values.next();
		return total;
	}

	static function pairs(values:KeyValueIterable<String, Int>):String {
		var text = "";
		for (key => value in values)
			text += key + value;
		return text;
	}

	static function run(runner:Runner):Int
		return runner.run(2);

	static function runEach<T:Runner>(runners:Array<T>):Array<Int>
		return [for (runner in runners) runner.run(3)];

	static function runNullable(?runner:Runner):Null<Int>
		return runner?.run(4);

	static function use(store:Store):String {
		var deleted = store.delete("a");
		var close = store.closeAll == null ? "no close" : store.closeAll();
		return [store.name, store.get("a") ?? "deleted", '$deleted', '${store.size()}', close].join(" ");
	}

	static function main() {
		t("for over iterator", () -> sum(countTo(4)));
		t("by hand", () -> byHand(countTo(4)));
		t("for over iterable", () -> sumAll(range(4)));
		t("type parameter", () -> collect(countTo(3)));
		t("Lambda", () -> [
			Lambda.count(range(4)),
			Lambda.array(range(3)).length,
			Lambda.has(range(3), 2) ? 1 : 0
		]);
		t("array iterator", () -> sum([1, 2].iterator()));
		t("map iterator", () -> sum([1 => 5].iterator()));
		t("array iterable", () -> sumAll([1, 2]));
		t("empty", () -> sum(countTo(0)));
		t("key value", () -> {
			var names = ["a", "b"];
			var i = 0;
			var next = () -> {key: names[i], value: i++};
			return pairs({keyValueIterator: () -> {hasNext: () -> i < 2, next: next}});
		});
		t("map pairs", () -> pairs(["k" => 1]));
		t("untyped iterator", () -> {
			var loose:Dynamic = countTo(3);
			return [sum(loose), loose.hasNext() ? 1 : 0, (range(2) : Dynamic).iterator().next()];
		});

		t("literal", () -> run({run: x -> x + 1}));
		t("object", () -> run(new Doubler()));
		t("null", () -> run(null));
		t("constraint", () -> runEach([new Doubler()]));
		t("nullable", () -> [runNullable({run: x -> x + 1}), runNullable(new Doubler()), runNullable()]);
		t("method value", () -> {
			var runner:Runner = {run: x -> x + 1};
			var method = runner.run;
			return method(5);
		});
		t("ruby names", () -> {
			var data = ["a" => "x", "b" => "y"];
			var store:Store = {
				name: "store",
				get: key -> data.get(key),
				delete: key -> data.remove(key),
				size: () -> [for (key in data.keys()) key].length
			};
			return use(store);
		});
		t("optional method", () -> use({
			name: "fixed",
			get: key -> key,
			delete: key -> false,
			size: () -> 9,
			closeAll: () -> "closed"
		}));
	}
}
