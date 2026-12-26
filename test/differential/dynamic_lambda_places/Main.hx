// A lambda in a place that is `Dynamic`: a result, a part of an array or a structure,
// a map value, or an argument whose type parameter another argument gives as `Dynamic`.
// Haxe types `a` and `b` as Int from `a + b`, and the call can pass any value.
typedef Row = {f:Dynamic};

class Box<T> {
	final item:T;

	public function new(item:T) {
		this.item = item;
	}

	public function with<S>(others:Array<S>, f:(T, S, S) -> Dynamic):Dynamic {
		return f(item, others[0], others[1]);
	}
}

class Main {
	static function made():Dynamic {
		return function(a, b) return a / 2 + b;
	}

	static function plus():Dynamic
		return (a, b) -> a + b;

	static function reduce<T>(items:Array<T>, f:(T, T) -> T):T {
		var out = items[0];
		for (i in 1...items.length)
			out = f(out, items[i]);
		return out;
	}

	static function show(name:String, run:() -> Dynamic) {
		try
			Sys.println(name + " " + Std.string(run()))
		catch (e:Dynamic)
			Sys.println(name + " raised " + Std.string(e));
	}

	static function typed(f:Dynamic):Dynamic
		return f(1.5, 2);

	static function main() {
		show("return div", () -> {
			var f = made();
			return f(3, 1.5);
		});
		show("return plus text", () -> {
			var f = plus();
			return f("a", "b");
		});
		show("return plus num", () -> {
			var f = plus();
			return f(1, 2.5);
		});
		show("return plus mix", () -> {
			var f = plus();
			return f("a", 1);
		});
		show("array", () -> {
			var l:Array<Dynamic> = [(a, b) -> a + b, (a) -> a * 2];
			return l[0]("x", null) + "|" + l[1](1.5);
		});
		show("object", () -> {
			var o:Row = {f: (a, b) -> a + b};
			return o.f("x", 2);
		});
		show("object cmp", () -> {
			var o:Row = {f: (a, b) -> a > b};
			return o.f("b", "a");
		});
		show("object eq", () -> {
			var o:Row = {f: (a, b) -> a == b};
			return o.f(1, 1.0);
		});
		show("neg", () -> {
			var o:Row = {f: (a) -> -a};
			return o.f(1.5);
		});
		show("string", () -> {
			var o:Row = {f: (a, b) -> "" + (a + b)};
			return o.f(0.5, 0.5);
		});
		show("arg", () -> typed((a, b) -> a + b));
		var dyn:Array<Dynamic> = ["a", 1, 2.5];
		show("reduce dynamic", () -> reduce(dyn, (a, b) -> a + b));
		show("reduce text", () -> reduce(["a", "b"], (a, b) -> a + b));
		show("reduce float", () -> reduce([1.5, 2], (a, b) -> a + b));
		show("map", () -> dyn.map(x -> x + 1).join("|"));
		show("fold", () -> Lambda.fold(dyn, (x, acc) -> acc + x, 0));
		show("nested", () -> {
			var o:Dynamic = {f: (a, b) -> a + b, l: [(a) -> a + 1]};
			return o.f("x", 2) + o.l[0]("y");
		});
		show("nested return", () -> {
			var f:Dynamic = () -> (a, b) -> a + b;
			return f()("x", 2);
		});
		show("map value", () -> {
			var m:Map<String, Dynamic> = ["k" => (a) -> a + 2];
			return m["k"]("x");
		});
		show("typed ints", () -> {
			var o = {f: (a:Int, b:Int) -> a + b};
			return o.f(1, 2);
		});
		show("generic class", () -> {
			var item:Dynamic = "a";
			var box = new Box<Dynamic>(item);
			return box.with(dyn, (a, b, c) -> (a + 1) + "/" + (c + b) + "/" + (b + c));
		});
		var any:Array<Dynamic> = ["a", null, true];
		show("reduce null", () -> reduce(any, (a, b) -> a + b));
	}
}
