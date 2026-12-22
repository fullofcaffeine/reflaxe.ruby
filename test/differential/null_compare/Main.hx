// Reflect.compare and the ordered String comparisons with null, as on the interpreter (bead
// haxe_ruby-jlqg.94). The interpreter compares null with any other value as "unordered":
// Reflect.compare gives -1 when exactly one side is null, whichever side it is, and each of <, <=,
// >, and >= is false. Two nulls are equal: Reflect.compare gives 0, and <= and >= are true. The
// runtime gave 1 for a null left side of Reflect.compare, and read a null String as empty text for
// <, so `null < "a"` was true. Haxe leaves these results unspecified; the interpreter is the
// oracle, and the fixture keeps to the cases where one side is null. A comparison without null
// keeps its result. Two Ints behind a String type compare as numbers, as on the interpreter (the
// runtime compared their text). Sorting with nulls must still end; only the length is printed,
// because the order is unspecified.
enum Shape {
	Dot;
	Box(size:Int);
}

class Thing {
	public function new() {}
}

class Main {
	static function make<T>(value:Null<T>):Null<T>
		return value;

	static function check(label:String, run:Void->Dynamic):Void {
		try {
			Sys.println(label + " gave " + Std.string(run()));
		} catch (e:Dynamic) {
			Sys.println(label + " failed");
		}
	}

	static function main() {
		reflectStrings();
		reflectOthers();
		ordered();
		present();
	}

	static function reflectStrings() {
		var s:String = make(null);
		var other:String = make(null);
		check("null a", () -> Reflect.compare(s, "a"));
		check("a null", () -> Reflect.compare("a", s));
		check("null empty", () -> Reflect.compare(s, ""));
		check("empty null", () -> Reflect.compare("", s));
		check("null null", () -> Reflect.compare(s, other));
		var compare = Reflect.compare;
		check("value null a", () -> compare(s, "a"));
		check("value a null", () -> compare("a", s));
		check("value null null", () -> compare(s, other));
		var words:Array<String> = [make("b"), s, make("a"), other, make("c")];
		words.sort(Reflect.compare);
		check("sort", () -> words.length);
	}

	static function reflectOthers() {
		var none:Dynamic = make(null);
		check("null 1", () -> Reflect.compare(none, 1));
		check("1 null", () -> Reflect.compare(1, none));
		check("null 0", () -> Reflect.compare(none, 0));
		check("null -1", () -> Reflect.compare(none, -1));
		check("null 1.5", () -> Reflect.compare(none, 1.5));
		check("1.5 null", () -> Reflect.compare(1.5, none));
		check("null true", () -> Reflect.compare(none, true));
		check("false null", () -> Reflect.compare(false, none));
		check("null array", () -> Reflect.compare(none, [1]));
		check("array null", () -> Reflect.compare([1], none));
		check("null structure", () -> Reflect.compare(none, {a: 1}));
		check("structure null", () -> Reflect.compare({a: 1}, none));
		check("null instance", () -> Reflect.compare(none, new Thing()));
		check("instance null", () -> Reflect.compare(new Thing(), none));
		check("null enum", () -> Reflect.compare(none, Dot));
		check("enum null", () -> Reflect.compare(Box(1), none));
		var numbers:Array<Null<Int>> = [3, null, 1, null, 2];
		numbers.sort(Reflect.compare);
		check("sort numbers", () -> numbers.length);
	}

	static function ordered() {
		var s:String = make(null);
		var other:String = make(null);
		check("null < a", () -> s < "a");
		check("null <= a", () -> s <= "a");
		check("null > a", () -> s > "a");
		check("null >= a", () -> s >= "a");
		check("a < null", () -> "a" < s);
		check("a <= null", () -> "a" <= s);
		check("a > null", () -> "a" > s);
		check("a >= null", () -> "a" >= s);
		check("null < empty", () -> s < "");
		check("null <= empty", () -> s <= "");
		check("null >= empty", () -> s >= "");
		check("empty <= null", () -> "" <= s);
		check("null < null", () -> s < other);
		check("null <= null", () -> s <= other);
		check("null > null", () -> s > other);
		check("null >= null", () -> s >= other);
		var words:Array<String> = [make("b"), s, make("a")];
		words.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		check("sort by <", () -> words.length);
	}

	static function present() {
		var a:String = make("a");
		var b:String = make("b");
		check("present compare", () -> Reflect.compare(a, b) + " " + Reflect.compare(b, a) + " " + Reflect.compare(a, make("a")));
		check("present numbers", () -> Reflect.compare(1, 2) + " " + Reflect.compare(2.5, 1) + " " + Reflect.compare(3, 3));
		check("present ordered", () -> [a < b, a <= b, a > b, a >= b, a <= make("a"), "é" > "z"].join(" "));
		var words = [make("pear"), make("apple"), make("fig")];
		words.sort(Reflect.compare);
		check("present sort", () -> words.join(" "));
		var large:Dynamic = 123;
		var small:Dynamic = 9;
		var left:String = large;
		var right:String = small;
		check("Int text", () -> [left<right, left>right, left <= left].join(" "));
	}
}
