// Cases from the null handling area that do not match the interpreter today:
// a skipped optional argument before a default one, default arguments of a
// local function, assignment to an optional structure field, the text of a whole-number Float, and
// one Std.isOfType result.
// Each case runs in a helper that catches an exception, so one failure does not hide the
// next case. From the 2026-11-29 compiler review.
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
			p(c * 2);
			p(ni() == null);
			p(ni(3));
		});
		t("std", () -> {
			p(Std.string(null));
			p(Std.isOfType(null, String));
			p(Std.isOfType(1, Int));
			p(Std.isOfType(1, Float));
			p(Std.isOfType(1.5, Int));
			p(Std.isOfType(1.0, Int));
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
