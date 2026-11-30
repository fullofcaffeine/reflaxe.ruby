// Checks calls of a function that is stored in a field: a structure field, an instance field,
// a static field, a `dynamic function`, an array element, a map value, a returned function, and a
// field of a Dynamic value. From the 2026-11-29 compiler review.
typedef Ops = {inc:Void->Int, add:Int->Int}

class H {
	public var cb:Int->Int;

	public static var scb:Int->Int = x -> x * 3;

	public var arr:Array<Int->Int>;

	public function new() {
		cb = x -> x + 1;
		arr = [x -> x + 7];
	}

	public dynamic function dyn(x:Int):Int
		return x + 10;

	public function run(n:Int):Int
		return cb(n) + this.cb(n);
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

	static function mk():Ops {
		var n = 0;
		return {inc: () -> ++n, add: (k) -> n += k};
	}

	static function main() {
		t("anon-infer", () -> {
			var o = {f: function(a:Int) return a + 1};
			p(o.f(2));
		});
		t("anon-typedef", () -> {
			var o = mk();
			p(o.inc());
			p(o.add(5));
		});
		t("anon-local", () -> {
			var o = mk();
			var f = o.inc;
			p(f());
		});
		t("anon-arg", () -> {
			function use(o:{f:Int->Int})
				return o.f(3);
			p(use({f: x -> x * 2}));
		});
		t("cls-field", () -> {
			var h = new H();
			p(h.cb(2));
		});
		t("cls-field-in-method", () -> {
			var h = new H();
			p(h.run(2));
		});
		t("cls-static", () -> {
			p(H.scb(2));
		});
		t("cls-dyn", () -> {
			var h = new H();
			p(h.dyn(1));
			h.dyn = function(x) return x - 1;
			p(h.dyn(1));
		});
		t("arr-el", () -> {
			var h = new H();
			p(h.arr[0](1));
			var fs = [() -> 1];
			p(fs[0]());
			var m = ["k" => (x:Int) -> x + 1];
			p(m["k"](1));
		});
		t("ret-call", () -> {
			function mkf()
				return (x:Int) -> x * 2;
			p(mkf()(4));
		});
		t("dyn-field", () -> {
			var d:Dynamic = {f: (a:Int) -> a * 2};
			p(d.f(4));
		});
		t("nested", () -> {
			var o = {inner: {g: () -> "deep"}};
			p(o.inner.g());
		});
	}
}
