// Area fixture: custom iterators, static extensions, switch forms (string, range, tuple, array, structure), bit flags, Date, StringBuf, Lambda, List, trace, operator precedence, and haxe.Json. Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. From the 2026-11-29 compiler review.
using StringTools;

class It {
	var i = 0;
	var n:Int;

	public function new(n)
		this.n = n;

	public function hasNext()
		return i < n;

	public function next()
		return i++;
}

class Coll {
	var a:Array<String>;

	public function new(a)
		this.a = a;

	public function iterator():Iterator<String>
		return a.iterator();

	public function keyValueIterator()
		return a.keyValueIterator();
}

class Main {
	static function t(name:String, f:Void->Void) {
		try {
			f();
		} catch (e:Dynamic) {
			Sys.println(name + " EXC " + Std.string(e));
		}
	}

	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static var counter = 0;

	static function next():Int
		return ++counter;

	static function main() {
		t("custom-iter", () -> {
			var s = 0;
			for (x in new It(4))
				s += x;
			p(s);
			var out = "";
			for (x in new Coll(["a", "b"]))
				out += x;
			p(out);
			for (k => v in new Coll(["q"]))
				p(k + v);
			var it:Iterable<String> = new Coll(["z"]);
			for (x in it)
				p(x);
			p(Lambda.array(new Coll(["m", "n"])));
		});
		t("using", () -> {
			p("  x ".trim().lpad("0", 4));
			p("abc".startsWith("ab"));
			p("a,b".replace(",", ";"));
		});
		t("switch-str", () -> {
			function f(s:String)
				return switch (s) {
					case "a" | "b": 1;
					case "": 2;
					case null: 3;
					case x if (x.length > 3): 4;
					default: 5;
				}
			p([f("a"), f("b"), f(""), f(null), f("long"), f("zz")]);
		});
		t("switch-int-range", () -> {
			function f(n:Int)
				return switch (n) {
					case 0: "zero";
					case 1 | 2 | 3: "small";
					case x if (x < 0): "neg";
					case x if (x > 100): "huge";
					default: "mid";
				}
			p([f(0), f(2), f(-5), f(500), f(50)]);
		});
		t("switch-float", () -> {
			function f(n:Float)
				return switch (n) {
					case 0: "zero";
					case 1.5: "x";
					default: "other";
				}
			p([f(0), f(0.0), f(1.5), f(2)]);
		});
		t("switch-bool-tuple", () -> {
			function f(a:Bool, b:Bool)
				return switch [a, b] {
					case [true, true]: "tt";
					case [true, false]: "tf";
					case [false, _]: "f_";
				}
			p([f(true, true), f(true, false), f(false, true)]);
		});
		t("switch-sideeffect", () -> {
			counter = 0;
			var r = switch (next()) {
				case 1: "one";
				case 2: "two";
				default: "many";
			}
			p(r + counter);
			var r2 = switch (next()) {
				case v if (v > 5): "big";
				case v if (v == 2): "two";
				default: "d";
			}
			p(r2 + counter);
		});
		t("switch-arr", () -> {
			function f(a:Array<Int>)
				return switch (a) {
					case []: "empty";
					case [x]: "one" + x;
					case [x, y]: "two" + (x + y);
					case [1, _, _]: "one-three";
					default: "many";
				}
			p([f([]), f([5]), f([1, 2]), f([1, 2, 3]), f([2, 2, 3]), f([1, 2, 3, 4])]);
		});
		t("switch-obj", () -> {
			function f(o:{k:String, v:Int})
				return switch (o) {
					case {k: "a", v: v}: "a" + v;
					case {v: 0}: "zero";
					case {k: k}: k;
				}
			p([f({k: "a", v: 1}), f({k: "b", v: 0}), f({k: "c", v: 5})]);
		});
		t("ternary-chain", () -> {
			var n = 5;
			var s = n < 3 ? "a" : n < 6 ? "b" : "c";
			p(s);
			var f = n > 3 ? 1.5 : 2;
			p(f);
			var d:Dynamic = n > 3 ? "str" : 5;
			p(d);
		});
		t("string-switch-default-void", () -> {
			var log = [];
			for (s in ["x", "y", "z"])
				switch (s) {
					case "x": log.push(1);
					case "y":
					default: log.push(3);
				}
			p(log);
		});
		t("nested-fn-return", () -> {
			function outer() {
				var r = [1, 2, 3].map(function(x) {
					if (x == 2)
						return -1;
					return x;
				});
				return r;
			}
			p(outer());
		});
		t("lambda-in-loop-return", () -> {
			function find(a:Array<Int>) {
				for (x in a) {
					var ok = Lambda.exists([1, 2], y -> y == x);
					if (ok)
						return x;
				}
				return -1;
			}
			p(find([5, 2, 1]));
		});
		t("bitflags", () -> {
			var f = 0;
			f |= 1 << 2;
			f |= 1 << 0;
			p(f & 4 != 0);
			p(f);
			p((f & ~1));
			p(f ^ 5);
		});
		t("cmp-chain", () -> {
			var a = 1;
			var b = 2;
			p(a < b == true);
			p((a > b) != (b > a));
			p(a == 1 && b == 2 || false);
			p(!(a == b));
		});
		t("string-mult", () -> {
			var s = "";
			for (i in 0...3)
				s += "ab";
			p(s);
			p("x".code + 1);
			p("a" < "b" ? "lt" : "ge");
		});
		t("date", () -> {
			var d = new Date(2020, 0, 15, 10, 30, 45);
			p(d.getFullYear());
			p(d.getMonth());
			p(d.getDate());
			p(d.getHours());
			p(d.getDay());
			p(d.toString());
			var d2 = Date.fromString("2021-03-04 05:06:07");
			p(d2.getMinutes());
		});
		t("stringbuf", () -> {
			var b = new StringBuf();
			b.add("a");
			b.add(1);
			b.add(null);
			b.add(1.5);
			b.add([1]);
			b.addChar(66);
			p(b.toString());
		});
		t("lambda", () -> {
			p(Lambda.map([1, 2], x -> x * 2));
			p(Lambda.filter([1, 2, 3], x -> x != 2));
			p(Lambda.fold([1, 2, 3], (x, a) -> a + x, 10));
			p(Lambda.empty([]));
			p(Lambda.concat([1], [2]));
			p(Lambda.findIndex([1, 2], x -> x == 2));
			p(Lambda.foreach([1, 2], x -> x > 0));
		});
		t("list", () -> {
			var l = new List<Int>();
			l.add(1);
			l.push(0);
			l.add(2);
			p(l.length);
			p(l.first());
			p(l.last());
			p(l.pop());
			p(l.join(","));
			p(l.remove(2));
			p(l.isEmpty());
			p(Lambda.array(l));
			p(l.map(x -> x + 1).first());
			p(l.toString());
		});
		t("timer-sys", () -> {
			p(Sys.getEnv("HX_NOPE_NOT_SET") == null);
			p(haxe.Timer.stamp() > 0);
		});
		// The cases below moved here from area_misc_gaps on 2026-12-01.
		t("trace", () -> {
			trace("hello");
			trace([1, 2]);
			trace(null);
			trace({a: 1}.a);
		});
		t("intdiv", () -> {
			var a = 7;
			var b = 2;
			var q = Std.int(a / b);
			p(q);
			p(a / b);
			var r:Float = a / b;
			p(r);
		});
		t("precedence", () -> {
			p((1 + 2) * 3);
			p(-2 * -3);
			p(2 - -3);
			p(!true || true);
			p(1 << 2 + 1);
			p(7 & 3 == 3);
			p(10 - 2 - 3);
			p(2 * 3 % 4);
			p(1 - (2 - 3));
			p(-(-1));
			var x = 5;
			p(-x * 2);
			p(~x + 1);
		});
		t("json", () -> {
			var o = haxe.Json.parse('{"a":1,"b":[1,2,{"c":null}],"d":"s","e":1.5,"f":true}');
			p(o.a);
			p(o.b[2].c);
			p(o.b.length);
			p(haxe.Json.stringify({x: 1, y: ([1, "a", null] : Array<Dynamic>), z: {w: true}}));
			p(haxe.Json.stringify("q\"\n"));
			p(haxe.Json.stringify([0.5, 2.5]));
			p(Reflect.fields(o).length);
		});
	}
}
