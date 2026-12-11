// Checks Array.push whose value is discarded. In statement position the compiler emits Ruby's
// `push` without reading the new length; where the value is used it still reads the length.
// The receiver and the argument are each evaluated once, in order. For bead haxe_ruby-d4ue.4.
class Holder {
	public var items:Array<String> = [];

	public function new() {}

	public function add(item:String):Void {
		items.push(item);
	}
}

class Main {
	static var calls = 0;

	static function bound(n:Int):Int {
		return n;
	}

	static function source(values:Array<Int>):Array<Int> {
		calls++;
		Sys.println("receiver " + calls);
		return values;
	}

	static function next():Int {
		calls++;
		Sys.println("argument " + calls);
		return calls * 100;
	}

	static function main() {
		var values = [1];
		values.push(2);
		var length = values.push(3);
		Sys.println(values.join(",") + " length=" + length);

		source(values).push(next());
		Sys.println(values.join(",") + " calls=" + calls);

		var pushAndCount = (value:Int) -> values.push(value);
		Sys.println("lambda value " + pushAndCount(7));

		var pushOnly = function(value:Int):Void {
			values.push(value);
		};
		pushOnly(8);
		Sys.println(values.join(","));

		if (values.push(9) > 5) {
			Sys.println("condition " + values.length);
		}

		var total = 0;
		for (i in 0...bound(3)) {
			values.push(i);
			total += values.push(-i);
		}
		Sys.println("loop total=" + total + " length=" + values.length);

		var nested = [[1]];
		nested[0].push(2);
		nested[nested.length - 1].push(3);
		Sys.println("nested " + nested[0].join(","));

		var texts:Array<String> = [];
		texts.push(null);
		texts.push("b");
		Sys.println("null element " + texts.length + " " + texts[0] + " " + texts[1]);

		var holder = new Holder();
		holder.add("x");
		holder.items.push("y");
		Sys.println("field " + holder.items.join(","));
	}
}
