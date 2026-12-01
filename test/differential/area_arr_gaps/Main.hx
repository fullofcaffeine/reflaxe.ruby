// Cases from the arrays area that do not match the interpreter today:
// a negative index reads from the end and writes without an error, the order of
// an unstable sort, join and concatenation with null elements, `==` and indexOf compare arrays by
// value (Haxe compares by identity).
// The order of the unstable sort is specific to the interpreter.
// Each case runs in a helper that catches an exception, so one failure does not hide the
// next case. From the 2026-11-29 compiler review.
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
		t("oob-read", () -> {
			var a = [1, 2, 3];
			p(a[3]);
			p(a[10]);
			p(a[-1]);
			var i = -1;
			p(a[i]);
			i = -2;
			p(a[i]);
			var s = ["a"];
			p(s[5]);
			p(s[i]);
		});
		t("neg-write", () -> {
			var a = [1, 2, 3];
			var i = -1;
			a[i] = 9;
			p(a);
		});
		t("sort", () -> {
			var a = [{k: 1, v: "a"}, {k: 0, v: "b"}, {k: 1, v: "c"}, {k: 0, v: "d"}, {k: 1, v: "e"}];
			haxe.ds.ArraySort.sort(a, (x, y) -> x.k - y.k);
			p([for (x in a) x.v].join(""));
			var n = [3, 1, 10, 2];
			n.sort((x, y) -> x - y);
			p(n);
			n.sort((x, y) -> y - x);
			p(n);
			var s = ["b", "a", "C"];
			s.sort(Reflect.compare);
			p(s);
			var f = [2.5, 1.5];
			f.sort(Reflect.compare);
			p(f);
			var big = [for (i in 0...20) {k: i % 3, i: i}];
			big.sort((x, y) -> x.k - y.k);
			p([for (x in big) x.i]);
		});
		t("misc", () -> {
			var a = [1, 2, 3];
			p(a.concat([4]));
			p(a);
			p(a.join("-"));
			a.reverse();
			p(a);
			p(a.copy() == a);
			var c = a.copy();
			c.push(1);
			p(a.length);
			p(a.map(x -> x * 2));
			p(a.filter(x -> x > 1));
			p(a.toString());
			p([].join(",") == "");
			p([null, 1].join(","));
			p([1.0, 2.5].join(","));
			p(([1, "a", null, true] : Array<Dynamic>).join("|"));
		});
		t("eq", () -> {
			var a = [1];
			var b = [1];
			p(a == b);
			p(a == a);
			p(a != b);
			var d1:Dynamic = a;
			var d2:Dynamic = b;
			p(d1 == d2);
			p([a].indexOf(b));
			p([a].contains(b));
			var x = [[1]];
			p(x.remove([1]));
		});
		t("null-el", () -> {
			var a:Array<Null<Int>> = [1, null, 3];
			p(a);
			p(a[1] == null);
			p(a.indexOf(null));
			var s:Array<String> = [null, "a"];
			p(s);
			p(s.join(""));
		});
	}
}
