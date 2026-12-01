// Area fixture: compound assignment and increment on locals, fields, array elements, map entries, and abstracts. Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. From the 2026-11-29 compiler review.
abstract Vec(Array<Int>) {
	public function new()
		this = [0, 0, 0];

	@:arrayAccess public inline function get(i:Int):Int
		return this[i];

	@:arrayAccess public inline function set(i:Int, v:Int):Int {
		this[i] = v;
		return v;
	}

	public function s()
		return this.join(",");
}

class C {
	public var f:Int = 0;

	public static var s:Int = 0;

	public var fl:Float = 1.5;
	public var str:String = "a";
	public var nn:Null<Int> = null;
	public var prop(get, set):Int;

	var _p:Int = 0;

	public var gets = 0;
	public var sets = 0;

	function get_prop() {
		gets++;
		return _p;
	}

	function set_prop(v) {
		sets++;
		return _p = v;
	}

	public function new() {}
}

class Main {
	static var cnt = 0;

	static function c():C {
		cnt++;
		return theC;
	}

	static var theC = new C();

	static function main() {
		var i = 0;
		var a = i++;
		var b = ++i;
		var d = i--;
		var e = --i;
		Sys.println('$a $b $d $e $i');
		var x = (i += 5);
		Sys.println('$x $i');
		x = (i -= 2) * (i *= 3);
		Sys.println('$x $i');
		var o = new C();
		Sys.println(o.f++);
		Sys.println(++o.f);
		Sys.println(o.f--);
		Sys.println(--o.f);
		Sys.println(o.f += 10);
		Sys.println(o.f);
		Sys.println(C.s++);
		Sys.println(++C.s);
		Sys.println(C.s += 4);
		Sys.println(C.s);
		var arr = [1, 2, 3];
		Sys.println(arr[0]++);
		Sys.println(++arr[1]);
		Sys.println(arr[2] *= 4);
		Sys.println(arr[2]--);
		Sys.println(arr);
		var k = 0;
		var m = new Map<String, Int>();
		m["a"] = 1;
		Sys.println(m["a"]++);
		Sys.println(++m["a"]);
		Sys.println(m["a"] += 5);
		Sys.println(m["a"]);
		var im = new Map<Int, Int>();
		im[3] = 1;
		Sys.println(im[3] *= 7);
		Sys.println(im[3]--);
		Sys.println(im[3]);
		var v = new Vec();
		Sys.println(v[1]++);
		Sys.println(++v[1]);
		Sys.println(v[2] += 9);
		Sys.println(v.s());
		Sys.println(o.prop++);
		Sys.println(++o.prop);
		Sys.println(o.prop += 3);
		Sys.println(o.prop);
		Sys.println(o.gets + " " + o.sets);
		Sys.println(o.fl++);
		Sys.println(o.fl);
		Sys.println(o.fl /= 2);
		Sys.println(o.str += "b");
		Sys.println(o.str);
		var s = "x";
		var t = (s += "y") + s;
		Sys.println(t);
		var f = 7;
		f %= 4;
		Sys.println(f);
		f <<= 3;
		Sys.println(f);
		f >>= 1;
		Sys.println(f);
		f |= 1;
		f ^= 3;
		f &= 14;
		Sys.println(f);
		f >>>= 1;
		Sys.println(f);
		var fl = 7.5;
		fl %= 2;
		Sys.println(fl);
		var ii = 7;
		var fd = ii / 2;
		Sys.println(fd);
		var j = 10;
		j = j++ + j;
		Sys.println(j);
		var w = 0;
		var z = [w++, w++, w];
		Sys.println(z);

		var an = {q: 1};
		Sys.println(an.q++);
		Sys.println(++an.q);
		Sys.println(an.q -= 10);
		var nested = [[1, 2], [3, 4]];
		nested[1][0] += 100;
		Sys.println(nested[1][0]++);
		Sys.println(nested);
		var bb = true;
		bb = bb && false;
		Sys.println(bb);
	}
}
