// Area fixture: evaluation order of operands, call arguments, array and map writes, and compound assignments. Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. From the 2026-11-29 compiler review.
class P {
	public var x:Int;
	public var arr:Array<Int>;

	public function new() {
		x = 0;
		arr = [1, 2, 3];
	}

	public function m(a:Int, b:Int, c:Int):String
		return a + "," + b + "," + c;
}

class Main {
	static var log:Array<String> = [];

	static function f(s:String, v:Int):Int {
		log.push(s);
		return v;
	}

	static function g(a:Int, b:Int, c:Int):Int
		return a * 100 + b * 10 + c;

	static function flush(tag:String) {
		Sys.println(tag + ": " + log.join(" "));
		log = [];
	}

	static function getP(p:P):P {
		log.push("getP");
		return p;
	}

	static function main() {
		Sys.println(g(f("a", 1), f("b", 2), f("c", 3)));
		flush("call");
		Sys.println(f("l", 1) + f("r", 2));
		flush("bin");
		Sys.println(f("l", 10) - f("m", 3) * f("r", 2));
		flush("bin2");
		var arr = [f("x", 1), f("y", 2), f("z", 3)];
		flush("arr");
		Sys.println(arr);
		var o = {a: f("oa", 1), b: f("ob", 2), c: f("oc", 3)};
		flush("obj");
		Sys.println(o.a + o.b + o.c);
		var i = 0;
		Sys.println(g(i++, i++, i++));
		Sys.println(i);
		i = 5;
		Sys.println(i + (i = 10) + i);
		i = 1;
		Sys.println((i++) + (i++) * (++i));
		var a = [10, 20, 30];
		i = 0;
		a[i++] = a[i++] + i;
		Sys.println(a + " " + i);
		a = [10, 20, 30];
		i = 0;
		a[f("idx", 1)] = f("val", 99);
		flush("assign");
		Sys.println(a);
		var p = new P();
		getP(p).x = f("rhs", 7);
		flush("field");
		Sys.println(p.x);
		getP(p).arr[f("i", 0)] += f("v", 5);
		flush("arrcomp");
		Sys.println(p.arr);
		Sys.println(p.m(f("1", 1), f("2", 2), f("3", 3)));
		flush("meth");
		var s = "" + f("s1", 1) + f("s2", 2) + f("s3", 3);
		flush("str");
		Sys.println(s);
		var x = 1;
		var y = x + (x = 5) * x;
		Sys.println(y);
		var m = new Map<String, Int>();
		m[{log.push("k"); "k";}] = f("mv", 3);
		flush("map");
		Sys.println(f("c1", 1) < f("c2", 2) ? f("t", 1) : f("e", 2));
		flush("tern");
		var n = new P();
		function mk(tag:String):P {
			log.push(tag);
			return n;
		}
		var q = [f("q1", 1), [f("q2", 2)][0], {v: f("q3", 3)}.v];
		flush("nest");
		Sys.println(g(i = 3, i + 1, i = i * 2));
		Sys.println(i);
	}
}
