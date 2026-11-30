// Area fixture: closures: captured locals, mutation through a capture, bind, and function values. Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. From the 2026-11-29 compiler review.
class Main {
	static function main() {
		var fs = [];
		for (i in 0...3)
			fs.push(function() return i * 10);
		Sys.println([for (f in fs) f()]);
		fs = [];
		var j = 0;
		while (j < 3) {
			var k = j;
			fs.push(() -> k + j);
			j++;
		}
		fs = [];
		for (x in [5, 6, 7]) {
			var y = x;
			fs.push(() -> {
				y++;
				return y;
			});
		}
		Sys.println([for (f in fs) f()]);
		Sys.println([for (f in fs) f()]);
		var c = 0;
		var inc = function() {
			c++;
			return c;
		};
		inc();
		inc();
		c += 10;
		Sys.println(inc());
		Sys.println(c);
		function fact(n:Int):Int
			return n <= 1 ? 1 : n * fact(n - 1);
		Sys.println(fact(6));
		function even(n:Int):Bool {
			function odd(m:Int):Bool
				return m == 0 ? false : even(m - 1);
			return n == 0 ? true : odd(n - 1);
		}
		Sys.println(even(10) + " " + even(7));
		var fib:Int->Int = null;
		fib = function(n) return n < 2 ? n : fib(n - 1) + fib(n - 2);
		Sys.println(fib(15));
		function counter() {
			var n = 0;
			return {inc: () -> ++n, get: () -> n};
		}
		var c1 = counter();
		var c2 = counter();

		var curry = a -> b -> c -> a + b * c;
		Sys.println(curry(1)(2)(3));
		var m = new Main();
		var bound = m.meth;
		m.v = 9;
		Sys.println(bound(1));
		var st = Main.stat;
		Sys.println(st(4));
		var arr = [3, 1, 2];
		arr.sort((a, b) -> a - b);
		Sys.println(arr);
		Sys.println(arr.map(x -> x * c).filter(x -> x > 26));
		var acc = [];
		for (i in 0...3)
			for (j2 in 0...2)
				acc.push(() -> i * 10 + j2);
		Sys.println([for (f in acc) f()]);
		var keyfs = [];
		var mp = ["a" => 1, "b" => 2];
		var ks = [for (k in mp.keys()) k];
		ks.sort(Reflect.compare);
		var self = 3;
		var fn = function(self2:Int) return self + self2;
		Sys.println(fn(4));
		var late = 1;
		var g = () -> late;
		late = 2;
		Sys.println(g());
		var z = (function(a) return a * 2)(21);
		Sys.println(z);
		var vf:Void->Void = function() {
			c = 1000;
		};
		vf();
		Sys.println(c);
		var dyn:Dynamic = function(a:Int, b:Int) return a - b;
		Sys.println(dyn(5, 3));
		Sys.println(Reflect.callMethod(null, dyn, [10, 4]));
		var thrower = () -> {
			throw "x";
			return 1;
		};
		try
			thrower()
		catch (e:String)
			Sys.println("caught " + e);

		Sys.println(apply(function(n) {
			if (n > 2)
				return "big";
			return "small";
		}, 3));
		var b2 = m.meth.bind(_);
		Sys.println(b2(2));
		var b3 = sub.bind(10, _);
		Sys.println(b3(3));
		var b4 = sub.bind(_, 1);
		Sys.println(b4(3));
	}

	static function sub(a:Int, b:Int)
		return a - b;

	static function apply(f:Int->String, n:Int)
		return f(n);

	var v = 1;

	function new() {}

	function meth(a:Int)
		return a + v;

	static function stat(a:Int)
		return a * 2;
}
