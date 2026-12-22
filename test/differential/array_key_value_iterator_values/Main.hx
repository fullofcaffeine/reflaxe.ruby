// The value of Array keyValueIterator, called later (bead haxe_ruby-jlqg.93). Its type is the
// class haxe.iterators.ArrayKeyValueIterator, and Haxe inlines that class's hasNext and next into a
// loop over such a value, so the loop reads the fields `current` and `array` of the iterator. The
// iterator that the runtime gave had neither, so the loop raised NoMethodError. The runtime
// iterator now has them. It also reads the array as the loop runs, as the Haxe class does: an
// element pushed during the loop is visited, also through a structure type and an untyped value.
// Read through an untyped value, its hasNext and next are found, and its text is the class name.
// The direct `for (k => v in a)` loop is in the fixture for comparison. A null receiver fails when
// the value is called; the fixture prints only that it failed.
class Main {
	static function make<T>(value:Null<T>):Null<T>
		return value;

	static function main() {
		inferred();
		annotated();
		structure();
		untypedValues();
		growing();
		edges();
	}

	static function inferred() {
		var a = ["a", "b", "c"];
		var entries = a.keyValueIterator;
		a = ["other"];
		var out = [];
		for (entry in entries())
			out.push(entry.key + "=" + entry.value);
		for (k => v in entries())
			out.push(k + ":" + v);
		Sys.println(out.join(" "));
	}

	static function annotated() {
		var a = [10, 20];
		var entries:Void->haxe.iterators.ArrayKeyValueIterator<Int> = a.keyValueIterator;
		var iterator = entries();
		var out = [];
		while (iterator.hasNext()) {
			var entry = iterator.next();
			out.push(entry.key + "=" + entry.value);
		}
		Sys.println(out.join(" ") + " again " + [for (entry in entries()) entry.value].join(","));
	}

	static function structure() {
		var a = [1.5, 2.5];
		var entries:Void->KeyValueIterator<Int, Float> = a.keyValueIterator;
		Sys.println([for (entry in entries()) entry.key + "=" + entry.value].join(" "));
	}

	static function untypedValues() {
		var d:Dynamic = ["x", "y"];
		var iterator:Dynamic = d.keyValueIterator();
		var out = [];
		while (iterator.hasNext()) {
			var entry:Dynamic = iterator.next();
			out.push(entry.key + "=" + entry.value);
		}
		var entries:Dynamic = d.keyValueIterator;
		var again:Dynamic = entries();
		out.push(again.hasNext() + "");
		Sys.println(out.join(" "));
		Sys.println(Std.string(again) + " " + Std.string([0].keyValueIterator()));
	}

	static function growing() {
		var a = [1, 2];
		var entries = a.keyValueIterator;
		var out = [];
		for (entry in entries()) {
			if (entry.key == 0)
				a.push(9);
			out.push(entry.key + "=" + entry.value);
		}
		Sys.println("class " + out.join(" "));
		var b = [1, 2];
		var typed:Void->KeyValueIterator<Int, Int> = b.keyValueIterator;
		out = [];
		for (entry in typed()) {
			if (entry.key == 0)
				b.push(9);
			out.push(entry.key + "=" + entry.value);
		}
		Sys.println("structure " + out.join(" "));
		var c:Array<Int> = [1, 2];
		var d:Dynamic = c;
		var iterator:Dynamic = d.keyValueIterator();
		out = [];
		while (iterator.hasNext()) {
			var entry:Dynamic = iterator.next();
			if (entry.key == 0)
				c.push(9);
			out.push(entry.key + "=" + entry.value);
		}
		Sys.println("untyped " + out.join(" "));
		var e = [1, 2];
		out = [];
		for (k => v in e) {
			if (k == 0)
				e.push(9);
			out.push(k + "=" + v);
		}
		Sys.println("direct " + out.join(" "));
	}

	static function edges() {
		var empty:Array<Int> = [];
		var entries = empty.keyValueIterator;
		Sys.println("empty " + [for (entry in entries()) entry.key].length);
		var none:Array<Int> = make(null);
		try {
			var f = none.keyValueIterator;
			var out = [];
			for (entry in f())
				out.push(entry.key);
			Sys.println("null gave " + out);
		} catch (e:Dynamic) {
			Sys.println("null failed");
		}
	}
}
