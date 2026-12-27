// The parameter of a lambda that goes to a `Dynamic` parameter. Haxe types `x` as
// Int from `x + 1`, or as String from `x + "!"`, and the call can pass any value.
// The place can be a local, a static variable, an assignment, a method argument,
// or a constructor argument.
class Holder {
	final run:Dynamic->Dynamic;

	public function new(run:Dynamic->Dynamic) {
		this.run = run;
	}

	public function call(value:Dynamic):Dynamic {
		return run(value);
	}
}

class Main {
	static var step:Dynamic->Dynamic = x -> x + 1;

	static function check(name:String, value:Void->Dynamic) {
		var text = try Std.string(value()) catch (e:Dynamic) "error";
		Sys.println(name + ": " + text);
	}

	static function apply(f:Dynamic->Dynamic, value:Dynamic):Dynamic {
		return f(value);
	}

	static function main() {
		var add:Dynamic->Dynamic = x -> x + 1;
		check("text + 1", () -> add("q"));
		check("2 + 1", () -> add(2));
		check("static", () -> step("q"));
		check("argument", () -> apply(x -> x + 1, "q"));
		check("reversed", () -> apply(x -> 1 + x, "q"));
		check("number + text", () -> apply(x -> x + "!", 3));
		check("null + text", () -> apply(x -> x + "!", null));
		check("array + text", () -> apply(x -> x + "!", [1.0]));
		check("constructor", () -> new Holder(x -> x + 1).call("q"));
		var both:Dynamic->Dynamic->Dynamic = (a, b) -> a + b;
		check("two", () -> both("q", 1));
		check("two reversed", () -> both(1, "q"));
		add = function(x) {
			var y = x + 1;
			return y;
		};
		check("assigned", () -> add("q"));
		check("sum of three", () -> apply(x -> x + 1 + 2, "q"));
		check("numbers", () -> apply(x -> x + 1 + 2, 4));
		check("order", () -> apply(x -> x > 1, null));
		check("typed", () -> {
			var typed:Int->Int = x -> x + 1;
			typed(1);
		});
		var fields:Dynamic = {a: 1, b: "x"};
		check("fields", () -> fields.a + fields.b + fields.a + fields.a);
	}
}
