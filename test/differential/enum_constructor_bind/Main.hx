// `bind` on an enum constructor, and a constructor as a value that is called with fewer arguments
// (haxe_ruby-jlqg.35). `Request` has a constructor `Method`, which replaces Ruby's own `method`.
enum Mark {
	Tag(id:Int, ?label:String);
	Range(?from:Int, ?to:String);
	Point(x:Int, y:Int);
}

enum Request {
	Method(name:String);
	Path(path:String, ?query:String);
	Empty;
}

class Main {
	static function show(name:String, value:Mark):Void {
		Sys.println(name + ": " + Std.string(value));
	}

	static function apply(make:Int->Mark):Mark {
		return make(9);
	}

	static function main():Void {
		var last = Tag.bind(_, "z");
		show("placeholder, value", last(2));
		var skipped = Tag.bind(1);
		show("optional skipped", skipped());
		var all = Tag.bind(1, "k");
		show("all bound", all());
		var open = Tag.bind(_);
		show("placeholder, skipped", open(3));
		var both = Tag.bind(_, _);
		show("two placeholders", both(3, "p"));
		var none = Range.bind();
		show("nothing bound", none());
		var second = Range.bind(_, "x");
		show("second bound", second(4));
		var first = Range.bind(5);
		show("first bound", first());
		var right = Point.bind(_, 2);
		show("required, right", right(4));
		var left = Point.bind(1, _);
		show("required, left", left(4));
		Sys.println("map: " + Std.string([1, 2].map(Tag.bind(_, "m"))));
		show("argument", apply(Point.bind(_, 7)));

		var make = Tag;
		show("value, fewer arguments", make(3));
		show("value, all arguments", make(3, "f"));
		var range = Range;
		show("value, no arguments", range());
		var typed:?Int->?String->Mark = Range;
		show("typed value", typed(4));
		var made = [Point];
		show("array element", made[0](1, 2));

		var requests = [Method, Path.bind(_, "q")];
		for (request in requests) {
			Sys.println("request: " + Std.string(request("a")));
		}
		var path = Path;
		Sys.println("request value: " + Std.string(path("b")) + " " + Std.string(Empty));
	}
}
