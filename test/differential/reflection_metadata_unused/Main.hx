// A program that never needs the class reflection metadata (`__hx_name`, `__hx_fields`):
// it converts only numbers, strings, enums of those and arrays of those to text, reads only
// structure fields that no class of the program has, and throws only a String and a
// haxe.Exception subclass. With -D reflaxe_ruby_prune_reflection_metadata the compiler
// leaves the metadata out of every class (snapshot case reflection_metadata_pruned), and
// the output must still match the interpreter. The program also uses what the analysis
// must follow without needing the metadata: virtual calls, `super`, an interface, a class
// iterator, a Map, and `Reflect.compare` and `Type.enumIndex`, which read none.
class Point {
	public var x:Int;
	public var y:Int;

	public function new(x:Int, y:Int) {
		this.x = x;
		this.y = y;
	}

	public function describe():String {
		return "(" + x + ", " + y + ")";
	}
}

class Point3 extends Point {
	public var z:Int;

	public function new(x:Int, y:Int, z:Int) {
		super(x, y);
		this.z = z;
	}

	override public function describe():String {
		return super.describe() + " at depth " + z;
	}
}

interface Shape {
	function area():Float;
}

class Rect implements Shape {
	var width:Float;
	var height:Float;

	public function new(width:Float, height:Float) {
		this.width = width;
		this.height = height;
	}

	public function area():Float {
		return width * height;
	}
}

class Countdown {
	var left:Int;

	public function new(left:Int) {
		this.left = left;
	}

	public function hasNext():Bool {
		return left > 0;
	}

	public function next():Int {
		return left--;
	}
}

class InputError extends haxe.Exception {}

enum Token {
	Num(value:Int);
	Word(text:String);
	End;
}

class Main {
	// No class of the program has both `w` and `h`, so the argument is always a structure.
	static function box(size:{w:Int, h:Int}):Int {
		return size.w * size.h;
	}

	static function main() {
		var points:Array<Point> = [new Point(1, 2), new Point3(3, 4, 5)];
		for (point in points) {
			Sys.println(point.describe());
		}

		var shapes:Array<Shape> = [new Rect(2, 3.5)];
		var total = 0.0;
		for (shape in shapes) {
			total += shape.area();
		}
		Sys.println("area " + total);

		for (n in new Countdown(3)) {
			Sys.println("count " + n);
		}

		var scores = new Map<String, Int>();
		scores.set("beta", 2);
		scores.set("alpha", 1);
		var names = [for (name in scores.keys()) name];
		names.sort(Reflect.compare);
		Sys.println(names.join(",") + " sum " + (scores.get("alpha") + scores.get("beta")));

		var tokens = [Num(7), Word("hi"), End];
		Sys.println(tokens);
		Sys.println(Std.string(tokens[1]) + " index " + Type.enumIndex(tokens[1]));

		Sys.println("box " + box({w: 3, h: 4}));
		Sys.println([1.5, 2.0, -0.25]);
		Sys.println(Lambda.count(points, point -> point.x > 1));

		try {
			throw new InputError("bad input");
		} catch (error:InputError) {
			Sys.println("caught " + error.message);
		}
		try {
			throw "plain text";
		} catch (error:String) {
			Sys.println("caught " + error);
		}
	}
}
