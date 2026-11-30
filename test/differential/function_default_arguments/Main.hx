// Checks default and optional arguments: local functions, function expressions, a typed
// function variable, skipped optional arguments of a method, constructor defaults, and a method
// used as a value. From the 2026-11-29 compiler review.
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

	static function main() {
		t("local-default", () -> {
			function f(a:Int = 5)
				return a;
			p(f());
			p(f(2));
		});
		t("local-opt", () -> {
			function g(?s:String)
				return s == null ? "none" : s;
			p(g());
			p(g("x"));
		});
		t("lambda-default", () -> {
			var add = function(a:Int, ?b:Int = 5) return a + b;
			p(add(1));
			p(add(1, 2));
		});
		t("typed-var", () -> {
			var h:?Int->String = function(?i:Int) return "h" + i;
			p(h());
			p(h(1));
		});
		t("method-skip", () -> {
			p(m(1, "d"));
			p(m(1));
			p(m(1, 2));
			p(sk("b"));
		});
		t("ctor", () -> {
			p(new D().v);
			p(new D(3).v);
			p(new D("z").s);
		});
		t("passed", () -> {
			function ap(f:?Int->Int)
				return f();
			p(ap(function(?x:Int) return x == null ? -1 : x));
		});
		t("method-as-value", () -> {
			var f = m;
			p(f(1));
			var g:Int->String = m.bind(_, 2, 3, "q");
			p(g(0));
		});
	}

	static function m(a:Int, ?b:Int, c:Int = 7, ?d:String):String
		return '$a $b $c $d';

	static function sk(?a:Int, b:String):String
		return '$a $b';
}

class D {
	public var v:Int;
	public var s:String;

	public function new(v:Int = 9, s:String = "dflt") {
		this.v = v;
		this.s = s;
	}
}
