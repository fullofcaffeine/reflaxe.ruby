// The Haxe text of values other than numbers (bead haxe_ruby-jlqg.19): a `toString` field of a
// structure and a `toString` method of a class, a class or an enum as a value, a function, an
// object without `toString`, a Map, and null elements. Both profiles print the text of the
// interpreter; see docs/profiles.md "Text Of Values".
// Each structure and each Map has one field or entry: the order is not specified.
import haxe.ds.StringMap;

enum Shape {
	Dot;
	Circle(radius:Float);
}

class Plain {
	public var n:Int;

	public function new(n:Int)
		this.n = n;
}

class Named {
	public function new() {}

	public function toString():String
		return "Named!";
}

class Derived extends Named {}

class Main {
	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function main() {
		// A toString field or method gives the text, also inside another value.
		p({toString: function() return "custom"});
		p([{toString: function() return "in array"}]);
		p({inner: {toString: function() return "in field"}});
		p("" + {toString: function() return "concat"});
		p(new Named());
		p(new Derived());
		p([new Named()]);
		p("" + new Named());
		p(["k" => new Named()]);
		// An object without toString prints the name of its class.
		p(new Plain(1));
		p([new Plain(1)]);
		// A class or an enum as a value.
		p(Main);
		p(Plain);
		p(Shape);
		p(String);
		p(Array);
		p(Int);
		p(Float);
		p(Bool);
		p(Math);
		p(haxe.ds.StringMap);
		p([Main, Shape]);
		p("" + Plain);
		p(Type.getClass(new Derived()));
		p(Type.resolveClass("Plain"));
		p(Type.resolveEnum("Shape"));
		// A function.
		p(function() {});
		p(Main.main);
		p([p]);
		// Enum values with Float arguments.
		p(Dot);
		p(Circle(2.0));
		p([Circle(1.5), Dot]);
		// Maps.
		p(["a" => 1.0]);
		p([1 => "x"]);
		p(["k" => ["i" => [1, 2]]]);
		p(["k" => {a: 1}]);
		p({m: ["a" => null]});
		p(new Map<String, Int>());
		var objects = new haxe.ds.ObjectMap<Plain, Shape>();
		objects.set(new Plain(1), Circle(1.0));
		p(objects);
		var none:Map<String, Int> = null;
		p(none);
		// Null elements.
		var floats:Array<Null<Float>> = [1.0, null];
		p(floats);
		p("" + floats);
		p(floats.concat([null]));
		p(floats.join(","));
		p(([1, "a", null, 2.0] : Array<Dynamic>).join("|"));
		var buffer = new StringBuf();
		buffer.add(1.0);
		buffer.add(null);
		buffer.add({a: 1});
		buffer.add(Dot);
		p(buffer.toString());
		// JSON numbers use the same Float text.
		p(haxe.Json.stringify([1.0, 2.5, 1e21, 1.0e-7, -0.0, Math.NaN, Math.POSITIVE_INFINITY]));
		p(haxe.Json.stringify({a: 3.0}, null, "  "));
	}
}
