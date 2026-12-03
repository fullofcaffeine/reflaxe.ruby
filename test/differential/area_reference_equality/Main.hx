// Checks that `==`, `!=`, and the Array search methods compare reference types
// (structures, class instances, arrays, closures, enum values with arguments)
// by identity and value types by value, with static, Dynamic, and
// type-parameter operands. `Dynamic` is the behavior under test here.
import haxe.ds.StringMap;

enum Shape {
	Dot;
	Circle(r:Int);
	Named(n:String, inner:Shape);
}

enum abstract Color(String) {
	var Red = "red";
	var Blue = "blue";
}

typedef Pt = {x:Int, y:Int};

class Box {
	public var v:Int;

	public function new(v:Int) {
		this.v = v;
	}

	public function get():Int
		return v;

	public static function make():Int
		return 2;
}

// The Ruby class of Loose defines `==`. Haxe `==` must not call it.
class Loose {
	public function new() {}

	@:native("==")
	public function looseEquals(other:Loose):Bool
		return true;
}

class SubBox extends Box {}

interface Tag {
	function tag():String;
}

class Tagged implements Tag {
	public function new() {}

	public function tag():String
		return "t";
}

class Main {
	static function p(label:String, v:Bool)
		Sys.println(label + "=" + (v ? "true" : "false"));

	static function pi(label:String, v:Int)
		Sys.println(label + "=" + v);

	static function same<T>(a:T, b:T):Bool
		return a == b;

	static function differ<T>(a:T, b:T):Bool
		return a != b;

	static function dynEq(a:Dynamic, b:Dynamic):Bool
		return a == b;

	static function find<T>(items:Array<T>, v:T):Int
		return items.indexOf(v);

	static function nan():Float
		return Math.NaN;

	static function one():Int
		return 1;

	static function oneF():Float
		return 1.0;

	static function str(s:String):String
		return s + "";

	static function main() {
		// anon
		var o1 = {v: 1};
		var o2 = {v: 1};
		var o3 = o1;
		p("anon-eq", o1 == o2);
		p("anon-ne", o1 != o2);
		p("anon-same", o1 == o3);
		var p1:Pt = {x: 1, y: 2};
		var p2:Pt = {x: 1, y: 2};
		p("typedef-eq", p1 == p2);
		p("typedef-same", p1 == p1);
		p("anon-null", o1 == null);
		// class
		var b1 = new Box(1);
		var b2 = new Box(1);
		p("class-eq", b1 == b2);
		p("class-same", b1 == b1);
		var sb:Box = new SubBox(1);
		p("class-sub", sb == b1);
		var t1:Tag = new Tagged();
		var t2:Tag = new Tagged();
		p("iface-eq", t1 == t2);
		p("iface-same", t1 == t1);
		var lo1 = new Loose();
		var lo2 = new Loose();
		p("loose-method", lo1.looseEquals(lo2));
		p("loose-eq", lo1 == lo2);
		p("loose-ne", lo1 != lo2);
		p("loose-same", lo1 == lo1);
		pi("loose-idx", [lo1, lo2].indexOf(lo2));
		p("loose-has", [lo1].contains(lo2));
		p("loose-dyn", dynEq(lo2, lo2));
		// arrays
		var a1 = [1];
		var a2 = [1];
		p("arr-eq", a1 == a2);
		p("arr-same", a1 == a1);
		p("arr-ne", a1 != a2);
		// strings
		p("str-eq", str("ab") == str("ab"));
		p("str-ne", str("ab") != str("ab"));
		p("enumabs", Red == Red);
		p("enumabs2", Red == Blue);
		// numbers
		p("int-float", one() == oneF());
		p("nan", nan() == nan());
		p("nan-ne", nan() != nan());
		var ni:Null<Int> = one();
		p("nullint", ni == 1);
		// closures
		var f1 = () -> 1;
		var f2 = () -> 1;
		var f3 = f1;
		p("fn-eq", f1 == f2);
		p("fn-same", f1 == f3);
		// enums
		p("enum-noarg", Dot == Dot);
		var c1 = Circle(1);
		var c2 = Circle(1);
		p("enum-arg", c1 == c2);
		p("enum-arg-same", c1 == c1);
		p("enum-arg-ne", c1 != c2);
		p("enum-mixed", c1 == Dot);
		p("enumEq", Type.enumEq(c1, c2));
		// maps
		var m1 = new StringMap<Int>();
		var m2 = new StringMap<Int>();
		p("map-eq", m1 == m2);
		p("map-same", m1 == m1);
		var mm1:Map<String, Int> = ["a" => 1];
		var mm2:Map<String, Int> = ["a" => 1];
		p("absmap-eq", mm1 == mm2);
		var sbuf1 = new StringBuf();
		var sbuf2 = new StringBuf();
		p("sbuf-eq", sbuf1 == sbuf2);
		var l1 = new List<Int>();
		var l2 = new List<Int>();
		p("list-eq", l1 == l2);
		var by1 = haxe.io.Bytes.alloc(2);
		var by2 = haxe.io.Bytes.alloc(2);
		p("bytes-eq", by1 == by2);
		var d1 = new Date(2020, 1, 1, 0, 0, 0);
		var d2 = new Date(2020, 1, 1, 0, 0, 0);
		p("date-eq", d1 == d2);
		// dynamic
		p("dyn-anon", dynEq(o1, o2));
		p("dyn-anon-same", dynEq(o1, o1));
		p("dyn-arr", dynEq(a1, a2));
		p("dyn-arr-same", dynEq(a1, a1));
		p("dyn-str", dynEq(str("x"), str("x")));
		p("dyn-int", dynEq(1, 1));
		p("dyn-int-float", dynEq(1, 1.0));
		p("dyn-null", dynEq(null, null));
		p("dyn-null2", dynEq(o1, null));
		p("dyn-class", dynEq(b1, b2));
		p("dyn-enum", dynEq(c1, c2));
		p("dyn-enum-same", dynEq(c1, c1));
		p("dyn-enum-noarg", dynEq(Dot, Dot));
		p("dyn-fn", dynEq(f1, f2));
		p("dyn-fn-same", dynEq(f1, f1));
		p("dyn-bool", dynEq(true, true));
		p("dyn-map", dynEq(m1, m2));
		// generic
		p("gen-anon", same(o1, o2));
		p("gen-anon-same", same(o1, o1));
		p("gen-arr", same(a1, a2));
		p("gen-str", same(str("x"), str("x")));
		p("gen-int", same(1, 1));
		p("gen-enum", same(c1, c2));
		p("gen-ne-arr", differ(a1, a2));
		p("gen-ne-str", differ(str("x"), str("x")));
		// mixed static
		var da:Dynamic = a1;
		p("mix-arr-dyn", a2 == da);
		p("mix-dyn-arr", da == a1);
		var ds:Dynamic = str("q");
		p("mix-str-dyn", ds == str("q"));
		// array searches
		pi("idx-arr", [a1].indexOf(a2));
		pi("idx-arr-same", [a1].indexOf(a1));
		pi("lidx-arr", [a1, a2].lastIndexOf(a1));
		p("has-arr", [[1]].contains([1]));
		p("has-arr-same", [a1].contains(a1));
		var xs = [a1, a2];
		p("rm-arr", xs.remove([1]));
		p("rm-arr-same", xs.remove(a2));
		pi("rm-len", xs.length);
		pi("idx-anon", [o1].indexOf(o2));
		pi("idx-anon-same", [o2, o1].indexOf(o1));
		p("has-anon", [o1].contains(o2));
		var os = [o1, o2];
		p("rm-anon", os.remove({v: 1}));
		p("rm-anon2", os.remove(o2));
		pi("idx-class", [b1, b2].indexOf(b2));
		pi("idx-enum", [c1].indexOf(c2));
		pi("idx-enum-same", [c2, c1].indexOf(c1));
		pi("idx-enum-noarg", [Circle(1), Dot].indexOf(Dot));
		p("has-enum", [c1].contains(Circle(1)));
		pi("idx-fn", [f1].indexOf(f2));
		pi("idx-fn-same", [f2, f1].indexOf(f1));
		pi("idx-str", [str("a"), str("b")].indexOf(str("b")));
		pi("lidx-str", [str("b"), str("b")].lastIndexOf(str("b")));
		p("has-str", [str("a")].contains(str("a")));
		var ss = [str("a"), str("b")];
		p("rm-str", ss.remove(str("a")));
		pi("idx-int", [1, 2, 3].indexOf(one() + 1));
		pi("idx-float", [1.5, 2.0].indexOf(oneF() + 1));
		pi("idx-nan", [nan()].indexOf(nan()));
		p("has-nan", [nan()].contains(nan()));
		var dynItems:Array<Dynamic> = [a1, o1, "s", 1, c1];
		pi("dynidx-arr", dynItems.indexOf(a2));
		pi("dynidx-arr-same", dynItems.indexOf(a1));
		pi("dynidx-anon", dynItems.indexOf(o2));
		pi("dynidx-anon-same", dynItems.indexOf(o1));
		pi("dynidx-str", dynItems.indexOf(str("s")));
		pi("dynidx-int", dynItems.indexOf(1));
		pi("dynidx-float", dynItems.indexOf(1.0));
		pi("dynidx-enum", dynItems.indexOf(c2));
		p("dynhas-arr", dynItems.contains(a2));
		p("dynrm-arr", dynItems.remove(a2));
		p("dynrm-arr-same", dynItems.remove(a1));
		pi("gen-find-arr", find([a1], a2));
		pi("gen-find-arr-same", find([a2, a1], a1));
		pi("gen-find-str", find([str("a")], str("a")));
		pi("from-idx", [a1, a2, a1].indexOf(a1, 1));
		pi("from-lidx", [a1, a2, a1].lastIndexOf(a1, 1));
		// lambda / list
		p("lambda-has", Lambda.has([a1], a2));
		p("lambda-has-same", Lambda.has([a1], a1));
		pi("lambda-idx", Lambda.indexOf([o1], o2));
		var l = new List<Array<Int>>();
		l.add(a1);
		p("list-rm", l.remove(a2));
		p("list-rm-same", l.remove(a1));
		p("method-closure-self", Reflect.compareMethods(b1.get, b1.get));
		// Two references to one static function are equal.
		var s1 = Box.make;
		var s2 = Box.make;
		p("static-fn", s1 == s2);
		p("static-fn-dyn", dynEq(s1, s2));
		pi("static-fn-idx", [s1].indexOf(s2));
		var boxClass:Class<Box> = Box;
		p("class-value", boxClass == Box);
		p("class-value-dyn", dynEq(Box, Box));
	}
}
