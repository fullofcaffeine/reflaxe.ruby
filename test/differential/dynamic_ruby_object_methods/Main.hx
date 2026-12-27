// Ruby gives each object methods such as `hash`, `then`, and `display`. They are
// no fields of a Haxe value: a read by name gives null and `hasField` is false.
class Box {
	public static var count = 1;

	public var width = 2;

	public function new() {}

	public function area():Int
		return width * width;

	public static function make():Box
		return new Box();
}

class Hashed {
	public var name = "n";

	public function new() {}

	public function hash():Int
		return 7;

	public function display():String
		return "shown";
}

class Child extends Hashed {}

enum Shape {
	Circle(radius:Int);
}

class Main {
	static final NAMES = [
		"hash",
		"then",
		"display",
		"method",
		"methods",
		"send",
		"dup",
		"clone",
		"freeze",
		"tap",
		"class",
		"extend",
		"itself",
		"inspect",
		"name",
		"ancestors",
		"allocate",
		"members",
		"with",
		"abs",
		"floor",
		"times",
		"size",
		"call",
		"curry",
		"arity",
		"to_s",
		"nope"
	];

	static function found(value:Dynamic):String {
		return [
			for (name in NAMES)
				if (Reflect.field(value, name) != null || Reflect.hasField(value, name)) name
		].join(" ");
	}

	static function main() {
		Sys.println("object: " + found(new Box()));
		Sys.println("own names: " + found(new Hashed()));
		Sys.println("inherited names: " + found(new Child()));
		Sys.println("class: " + found(Box));
		Sys.println("enum: " + found(Shape));
		Sys.println("enum value: " + found(Circle(1)));
		Sys.println("structure: " + found({hash: 1}));
		Sys.println("int: " + found(1));
		Sys.println("float: " + found(1.5));
		Sys.println("bool: " + found(true));
		Sys.println("function: " + found(() -> 1));
		Sys.println("method: " + found(new Box().area));
		Sys.println("array: " + found([1]));
		Sys.println("string: " + found("a"));

		var box:Dynamic = new Box();
		Sys.println(box.then == null);
		Sys.println(box.hash == null ? "no hash" : "hash");
		Sys.println("text: " + box.display);
		Sys.println(box.width + " " + box.area() + " " + Reflect.hasField(box, "width"));
		var hashed:Dynamic = new Child();
		Sys.println(hashed.hash() + " " + hashed.display() + " " + hashed.name);
		var type:Dynamic = Box;
		Sys.println(type.count + " " + type.make().width + " " + type.name);
	}
}
