// Area fixture: Array methods that agree with the interpreter (splice, slice, insert, remove, push and pop, resize, iteration, comprehension). Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. From the 2026-11-29 compiler review.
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
		t("oob-write", () -> {
			var a = [1, 2, 3];
			a[5] = 9;
			p(a);
			p(a.length);
			var b:Array<String> = [];
			b[2] = "x";
			p(b);
		});
		t("splice", () -> {
			var a = [1, 2, 3, 4, 5];
			p(a.splice(1, 2));
			p(a);
			a = [1, 2, 3, 4, 5];
			p(a.splice(-2, 1));
			p(a);
			a = [1, 2, 3, 4, 5];
			p(a.splice(1, 100));
			p(a);
			a = [1, 2, 3];
			p(a.splice(5, 1));
			p(a);
			a = [1, 2, 3];
			p(a.splice(1, -1));
			p(a);
			a = [1, 2, 3];
			p(a.splice(-10, 1));
			p(a);
			a = [1, 2, 3];
			p(a.splice(0, 0));
			p(a);
		});
		t("slice", () -> {
			var a = [1, 2, 3, 4, 5];
			p(a.slice(1, 3));
			p(a.slice(2));
			p(a.slice(-2));
			p(a.slice(1, -1));
			p(a.slice(3, 1));
			p(a.slice(10));
			p(a.slice(-10, 2));
			p(a.slice(0, 100));
			p(a.slice(-1, -3));
		});
		t("insert", () -> {
			var a = [1, 2, 3];
			a.insert(1, 9);
			p(a);
			a.insert(0, 8);
			p(a);
			a.insert(100, 7);
			p(a);
			a.insert(-1, 6);
			p(a);
			a.insert(-100, 5);
			p(a);
		});
		t("remove", () -> {
			var a = [1, 2, 3, 2];
			p(a.remove(2));
			p(a);
			p(a.remove(99));
			p(a.indexOf(2));
			p(a.indexOf(2, -1));
			p(a.lastIndexOf(2));
			p(a.indexOf(1, 1));
			p(a.contains(3));
			p([1, 2, 1].lastIndexOf(1, 1));
			p([1, 2, 1].lastIndexOf(1, -2));
			p([1, 2, 1].indexOf(1, -1));
		});
		t("stack", () -> {
			var a:Array<Int> = [];
			p(a.pop());
			p(a.shift());
			a.push(1);
			a.unshift(0);
			p(a.push(5));
			p(a);
			p(a.pop());
			p(a.shift());
			p(a);
			p(a.length);
		});
		t("resize", () -> {
			var a = [1, 2, 3];
			a.resize(5);
			p(a);
			a.resize(1);
			p(a);
			var b = [for (i in 0...3) i];
			p(b);
		});
		t("nested", () -> {
			var a = [[1], [2, 3]];
			a[0].push(9);
			p(a);
			var b = a.copy();
			b[1].push(4);
			p(a);
			p(a[1][2]);
			p(a.length + a[1].length);
		});
		t("iter", () -> {
			var a = [1, 2, 3];
			var it = a.iterator();
			p(it.hasNext());
			p(it.next());
			var kv = a.keyValueIterator();
			p(kv.next().key);
			p(Lambda.fold(a, (x, acc) -> x + acc, 0));
			p(Lambda.exists(a, x -> x == 2));
			p(Lambda.count(a));
			p(Lambda.array(Lambda.map(a, x -> x + 1)));
			p(Lambda.has(a, 3));
			p(Lambda.find(a, x -> x > 5));
			p(Lambda.indexOf(a, 3));
		});
		t("comp", () -> {
			p([for (i in 0...3) for (j in 0...2) i * j]);
			p([for (x in [1, 2, 3]) if (x != 2) x]);
			var m = [for (i in 0...3) i => i * i];
			p(m[2]);
			p([while (false) 1]);
			var i = 0;
			p([while (i < 3) i++]);
		});
		t("length", () -> {
			var a = [];
			a[0] = 1;
			p(a.length);
			var b = new Array<Int>();
			b.push(1);
			p(b.length);
			p([1, 2, 3].length);
			var n:Array<Int> = null;
			p(n == null);
		});
		t("vector", () -> {
			var v = new haxe.ds.Vector<Int>(3);
			p(v.length);
			v[0] = 5;
			p(v[0]);
			p(v.toArray().length);
		});
		t("str-arr", () -> {
			p(Std.string([[1, 2], [3]]));
			p(Std.string(["a", "b"]));
			p([1.5, 2].toString());
			p("" + [true, false]);
			p([[]]);
		});
		t("dynarr", () -> {
			var d:Dynamic = [1, 2, 3];
			p(d.length);
			p(d[1]);
			d.push(4);
			p(d.length);
			var a:Array<Dynamic> = [1, "s", 2.5];
			p(a[1]);
			p(Std.isOfType(d, Array));
		});
		t("loop-mod", () -> {
			var a = [1, 2, 3];
			var i = 0;
			while (i < a.length) {
				if (a[i] == 2)
					a.splice(i, 1)
				else
					i++;
			}
			p(a);
		});
		t("fill", () -> {
			var a = [for (_ in 0...3) []];
			a[0].push(1);
			p(a);
			var b = [0, 0];
			b[0]++;
			b[1] += b[0];
			p(b);
		});
	}
}
