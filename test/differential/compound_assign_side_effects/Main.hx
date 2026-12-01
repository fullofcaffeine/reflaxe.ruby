// Checks that a compound assignment or an increment evaluates its target one time: a call in
// the object (`c().f++`), an index with a side effect (`a[k++] += 10`), a Dynamic field, a map entry
// from a call, and the value of a postfix increment. From the 2026-11-29 compiler review.
class C {
	public var f:Int = 0;
	public var arr:Array<Int> = [0, 0, 0];

	public function new() {}
}

class Main {
	static var cnt = 0;
	static var theC = new C();

	static function c():C {
		cnt++;
		return theC;
	}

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
		t("post-field-call", () -> {
			cnt = 0;
			theC.f = 0;
			p(c().f++);
			p(c().f--);
			p(theC.f);
			p(cnt);
		});
		t("stmt-field-call", () -> {
			cnt = 0;
			theC.f = 0;
			c().f += 2;
			p(cnt);
			c().f++;
			p(cnt);
			c().f = c().f + 1;
			p(cnt);
			p(theC.f);
		});
		t("post-arr-idx", () -> {
			var a = [1, 2, 3];
			var k = 0;
			p(a[k++]++);
			p(k);
			p(a);
		});
		t("pre-arr-idx", () -> {
			var a = [1, 2, 3];
			var k = 0;
			p(++a[k++]);
			p(k);
			p(a);
		});
		t("stmt-arr-idx", () -> {
			var a = [1, 2, 3];
			var k = 0;
			a[k++] += 10;
			p(k);
			p(a);
			a[k++]++;
			p(k);
			p(a);
		});
		t("stmt-arr-call", () -> {
			cnt = 0;
			c().arr[0] += 1;
			p(cnt);
			c().arr[1]++;
			p(cnt);
			p(theC.arr);
		});
		t("val-arr-call", () -> {
			cnt = 0;
			p(c().arr[0] += 1);
			p(cnt);
			p(c().arr[1]++);
			p(cnt);
		});
		t("dyn-field", () -> {
			var d:Dynamic = {n: 1};
			d.n++;
			d.n += 5;
			p(d.n);
			p(d.n++);
			p(++d.n);
		});
		t("map-call", () -> {
			var calls = 0;
			var m = ["a" => 1];
			function gm() {
				calls++;
				return m;
			}
			gm()["a"] += 1;
			p(calls);
			gm()["a"]++;
			p(calls);
			p(m["a"]);
		});
		t("str-idx", () -> {
			var a = ["x", "y"];
			var k = 0;
			a[k++] += "!";
			p(a);
			p(k);
		});
		t("local-post-in-expr", () -> {
			var i = 5;
			var j = i++ * 2 + i;
			p(j);
			var k = i-- - --i;
			p(k);
			p(i);
		});
		t("float-post", () -> {
			var f = 1.5;
			p(f++);
			p(f);
			var a = [0.5];
			p(a[0]++);
			p(a[0]);
		});
		t("nullint", () -> {
			var n:Null<Int> = 1;
			n++;
			n += 2;
			p(n);
		});
	}
}
