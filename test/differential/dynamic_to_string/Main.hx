// toString() called on an untyped value (bead haxe_ruby-jlqg.91). The call used to be the
// Std.string text of every value, so null printed "null" and an Int printed its digits. It now
// looks up the member of the value, as reading `d.toString` does. A String, an Array, a Map, an
// object of a class with toString, and a structure with a toString function give their text, as
// on the interpreter. Null, an object of a class without toString, a structure without one, an
// Int, a Float, a Bool, an enum value, a function, and a class or enum used as a value fail. The
// fixture prints only that a call failed, because the message text belongs to each target.
enum Color {
	Red;
	Rgb(r:Int);
}

class Named {
	public function new() {}

	public function toString():String
		return "named";
}

class Plain {
	public function new() {}
}

class Main {
	static function check(label:String, value:Dynamic):Void {
		try {
			Sys.println(label + " gave " + value.toString());
		} catch (e:Dynamic) {
			Sys.println(label + " failed");
		}
	}

	static function main() {
		var map = new haxe.ds.StringMap<Int>();
		map.set("a", 1);
		check("String", "text");
		check("empty String", "");
		check("Array", [1, 2]);
		check("nested Array", [[1.5], null]);
		check("StringMap", map);
		check("IntMap", [1 => 2]);
		check("class with toString", new Named());
		check("structure with toString", {toString: () -> "structure"});
		check("null", null);
		check("class without toString", new Plain());
		check("structure without toString", {a: 1});
		check("Int", 1);
		check("Float", 1.5);
		check("Bool", false);
		check("enum value", Red);
		check("enum value with arguments", Rgb(1));
		check("function", () -> 1);
		check("class", Main);
		check("enum", Color);
		var values:Array<Dynamic> = ["in array", 7, new Named()];
		for (value in values) {
			try {
				Sys.println("element gave " + value.toString());
			} catch (e:Dynamic) {
				Sys.println("element failed");
			}
		}
		var d:Dynamic = new Named();
		Sys.println("Std.string " + Std.string(d) + " " + Std.string(null) + " " + Std.string(1));
		var text:Dynamic = d.toString;
		Sys.println("value " + text());
	}
}
