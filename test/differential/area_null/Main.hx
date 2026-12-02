// Area fixture: null handling: field and local defaults, equality with null, null-safe access, optional structure fields, and optional and default arguments. Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. From the 2026-11-29 compiler review.
typedef Opt = {?a:Int, ?b:String, c:Int}

class C {
	public var i:Int;
	public var f:Float;
	public var b:Bool;
	public var s:String;
	public var ni:Null<Int>;
	public var arr:Array<Int>;

	public static var si:Int;
	public static var sb:Bool;
	public static var sf:Float;

	public function new() {}

	public function opt(a:Int, ?b:Int, c:Int = 7, ?d:String):String
		return '$a $b $c $d';

	public function skip(?a:Int, b:String):String
		return '$a $b';

	public function dflt(a:String = "x", b:Bool = true, f:Float = 1.5, n:Null<Int> = null):String
		return '$a $b $f $n';

	public static function sopt(?a:Array<Int>, b = 3):String
		return '$a $b';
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

	static function ni(?v:Int):Null<Int>
		return v;

	static function main() {
		t("fielddef", () -> {
			var c = new C();
			p(c.i);
			p(c.f);
			p(c.b);
			p(c.s);
			p(c.ni);
			p(c.arr);
			p(C.si);
			p(C.sb);
			p(C.sf);
		});
		t("localdef", () -> {
			var i:Int;
			var s:String;
			i = 1;
			s = "a";
			p(i + s);
			var n:Null<Int> = null;
			p(n);
			p(n == null);
			var z:Null<Int> = 0;
			p(z == null);
			p(z == 0);
			var b:Null<Bool> = false;
			p(b == null);
			p(b == false);
		});
		t("eq", () -> {
			var a:Null<Int> = null;
			var b:Null<Int> = 0;
			p(a == b);
			p(a == null);
			p(null == a);
			p(a != 0);
			var s:String = null;
			p(s == "");
			p(s == null);
			p(s != "x");
			var d:Dynamic = null;
			p(d == 0);
			p(d == false);
			p(d == "");
			p(d == null);
			var f:Null<Float> = null;
			p(f == 0.0);
			var arr:Array<Int> = null;
			p(arr == null);
			p(arr != null);
		});
		t("truthy", () -> {
			var z = 0;
			var s = "";
			var b = false;
			p(z == 0 ? "zero" : "nz");
			var d:Dynamic = 0;
			p(d == 0);
			p(d == false);
			var e:Dynamic = "";
			p(e == null);
			var nb:Null<Bool> = null;
			p(nb == true);
			p(nb != true);
			if (nb == null)
				p("nullbool");
		});
		t("dynacc", () -> {
			var d:Dynamic = {x: 1, y: {z: "deep"}};
			p(d.x);
			p(d.y.z);
			p(d.missing);
			d.newf = 5;
			p(d.newf);
			p(Reflect.field(d, "x"));
			p(Reflect.field(d, "nope"));
			Reflect.setField(d, "x", 10);
			p(d.x);
			p(Reflect.fields(d).length);
			p(Reflect.deleteField(d, "x"));
			p(Reflect.hasField(d, "x"));
			p(d.x);
		});
		t("dyncall", () -> {
			var d:Dynamic = {f: (a:Int) -> a * 2, n: 3};
			p(d.f(4));
			p(d.n + 1);
			var fn = d.f;
			p(fn(5));
			var s:Dynamic = "hello";
			p(s.length);
			p(s.toUpperCase());
			p(s.charAt(1));
			var a:Dynamic = [3, 1, 2];
			p(a.length);
			p(a.join("-"));
			var c:Dynamic = new C();
			c.i = 4;
			p(c.i);
			p(c.opt(1));
		});
		t("nullsafe", () -> {
			var s:Null<String> = null;
			p(s?.length);
			p(s ?? "dflt");
			var q:Null<String> = "q";
			p(q?.length);
			p(q ?? "dflt");
			var z:Null<Int> = 0;
			p(z ?? 5);
			var f:Null<Bool> = false;
			p(f ?? true);
			var e:Null<String> = "";
			p((e ?? "x") == "");
			s ??= "set";
			p(s);
			q ??= "no";
			p(q);
			var c:C = null;
			p(c?.arr?.length);
		});
		t("ternnull", () -> {
			var s:String = null;
			var r = s != null ? s : "fallback";
			p(r);
			var n:Null<Int> = null;
			var m = n == null ? -1 : n;
			p(m);
			var z:Null<Int> = 0;
			p(z != null ? "set" : "unset");
		});
		t("retnull", () -> {
			function f(b:Bool):Null<Int> {
				if (b)
					return 1;
				return null;
			}
			p(f(true));
			p(f(false));
			function g():String {
				return null;
			}
			p(g() == null);
		});
		t("bool0", () -> {
			var a = [0, 1];
			var s = "";
			if (a[0] == 0)
				s += "z";
			var zero = 0;
			var cond = zero != 0;
			if (!cond)
				s += "f";
			var emp = "";
			if (emp.length == 0)
				s += "e";
			p(s);
		});
		t("dynbool", () -> {
			var d:Dynamic = 0;
			var s = "";
			if (d == 0)
				s += "a";
			var n:Dynamic = null;
			if (n)
				s += "T"
			else
				s += "F";
			var b:Dynamic = true;
			if (b)
				s += "t";
			p(s);
		});
		t("opt", () -> {
			var c = new C();
			p(c.opt(1));
			p(c.opt(1, 2));
			p(c.opt(1, 2, 3));
			p(c.opt(1, 2, 3, "d"));
			p(c.opt(1, null, 3));
			p(c.opt(1, "d"));
			p(c.skip("b"));
			p(c.skip(1, "b"));
			p(c.dflt());
			p(c.dflt("y", false));
			p(C.sopt());
			p(C.sopt([1]));
			p(C.sopt(null, 5));
			p(C.sopt(4));
		});
		t("optnull", () -> {
			function f(a:Int = 5)
				return a;
			p(f());
			p(f(2));
			function g(?s:String = "d")
				return s;
			p(g());
			p(g(null));
		});
		t("anon", () -> {
			var o:Opt = {c: 1};
			p(o.a);
			p(o.b);
			p(o.c);
			p(o.a == null);
			o.a = 5;
			p(o.a);
			p(Reflect.hasField(o, "b"));
			p(Reflect.hasField(o, "a"));
			var o2:Opt = {c: 2, b: null};
			p(Reflect.hasField(o2, "b"));
		});
		t("nullint-arith", () -> {
			var a:Null<Int> = 5;
			var b:Int = a;
			p(b + 1);
			p(a + 1);
			var c:Null<Float> = 1.5;
			p(ni() == null);
			p(ni(3));
		});
		t("std", () -> {
			p(Std.string(null));
			p(Std.isOfType(null, String));
			p(Std.isOfType(1, Int));
			p(Std.isOfType(1.5, Int));
			p(Std.isOfType("s", String));
			p(Std.isOfType(true, Bool));
			p(Std.isOfType([1], Array));
			p(Std.isOfType(1, Dynamic));
			p(Std.isOfType(null, Dynamic));
			p(Std.downcast(new C(), C) != null);
			p(Std.isOfType({}, C));
		});
	}
}
