// Cases from the miscellaneous area that do not match the interpreter today:
// the separator of a trace with more than one argument, the text of a
// whole-number Float, `%` in an expression under ruby_first, and haxe.Json.stringify of a Float.
// Each case runs in a helper that catches an exception, so one failure does not hide the
// next case. From the 2026-11-29 compiler review.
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
		t("trace", () -> {
			trace("hello");
			trace(1, 2, "x");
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
			p((a / b) * 2);
		});
		t("precedence", () -> {
			p(1 + 2 * 3 - 4 / 2);
			p((1 + 2) * 3);
			p(-2 * -3);
			p(2 - -3);
			p(!true || true);
			p(1 << 2 + 1);
			p(7 & 3 == 3);
			p(10 - 2 - 3);
			p(2 * 3 % 4);
			p(-3 % 2);
			p(1 - (2 - 3));
			p(8 / 4 / 2);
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
			p(o.d + o.e + o.f);
			p(haxe.Json.stringify({x: 1, y: ([1, "a", null] : Array<Dynamic>), z: {w: true}}));
			p(haxe.Json.stringify("q\"\n"));
			p(haxe.Json.stringify([1.0, 2.5]));
			p(Reflect.fields(o).length);
		});
	}
}
