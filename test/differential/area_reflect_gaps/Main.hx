// Cases from the reflection area that do not match the interpreter today:
// Type.getInstanceFields includes methods and Ruby names, the text of
// Type.typeof for a class or an enum, assignment to a field of a Reflect.copy, the text of a class,
// of an enum, and of a structure, an invalid cast that does not throw, and a call of a function
// field of a structure.
// One line prints a Ruby object address, so the Ruby text is different on each run.
// Each case runs in a helper that catches an exception, so one failure does not hide the
// next case. From the 2026-11-29 compiler review.
interface I {
	function hi():String;
}

class Base implements I {
	public var x:Int = 1;

	var priv:String = "p";

	public static var st:Int = 5;

	public function new() {}

	public function hi():String
		return "base";

	public function over():String
		return "b";

	public static function sm(a:Int):Int
		return a + 1;
}

class Sub extends Base {
	public var y:String = "y";

	public function new() {
		super();
	}

	override public function over():String
		return "s" + super.over();

	public function toString():String
		return "Sub!";
}

class Prop {
	public var v(get, set):Int;

	var _v = 2;

	function get_v()
		return _v * 10;

	function set_v(n) {
		_v = n;
		return n;
	}

	public var ro(default, null):Int = 3;
	public var nv(default, never):Int = 4;

	public function new() {}
}

enum E {
	A;
	B(n:Int, s:String);
}

class Gen<T> {
	public var v:T;

	public function new(v:T)
		this.v = v;

	public function get():T
		return v;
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

	static function main() {
		t("fields", () -> {
			var f = Type.getInstanceFields(Sub);
			f.sort(Reflect.compare);
			p(f);
			var cf = Type.getClassFields(Base);
			cf.sort(Reflect.compare);
			p(cf);
			var rf = Reflect.fields(new Sub());
			rf.sort(Reflect.compare);
			p(rf);
			var of = Reflect.fields({b: 1, a: 2});
			of.sort(Reflect.compare);
			p(of);
		});
		t("typeof", () -> {
			p(Type.typeof(1));
			p(Type.typeof(1.5));
			p(Type.typeof(1.0));
			p(Type.typeof("s"));
			p(Type.typeof(true));
			p(Type.typeof(null));
			p(Type.typeof([1]));
			p(Type.typeof({}));
			p(Type.typeof(A));
			p(Type.typeof(new Sub()));
			p(Type.typeof(() -> 1));
			p(Type.typeof(Sub));
		});
		t("copy", () -> {
			var o = {a: 1, b: [1]};
			var c = Reflect.copy(o);
			c.a = 2;
			c.b.push(2);
			p(o.a);
			p(o.b);
		});
		t("tostr", () -> {
			p(new Sub());
			p("" + new Sub());
			p([new Sub()]);
			p(Std.string(new Gen(5)).length > 0);
			p(A);
			p(B(1, "s"));
			p(Std.string(Sub));
			p(Std.string(E));
			var o = {
				x: 1,
				s: "s",
				n: null,
				a: [1],
				o: {y: 2.5}
			};
			p(o);
			p({});
			p({toString: () -> "custom"});
		});
		t("iface", () -> {
			var i:I = new Sub();
			p(i.hi());
			p(Std.isOfType(i, I));
			p(Std.isOfType(i, Base));
			p(Std.isOfType(i, Sub));
			p(Std.isOfType(new Base(), Sub));
			p(Std.downcast(new Base(), Sub));
			p((cast i : Sub).y);
			try {
				p(cast(new Base(), Sub));
			} catch (e:Dynamic) {
				p("cast failed");
			}
		});
		t("instfield", () -> {
			var s = new Sub();
			var m = Reflect.field(s, "hi");
			p(Reflect.callMethod(s, m, []));
			var o = {f: function(a:Int) return a + 1};
			p(Reflect.callMethod(o, Reflect.field(o, "f"), [1]));
			p(o.f(2));
			var h = o.f;
			p(h(3));
		});
	}
}
