// Area fixture: Type and Reflect: class and enum names, createInstance, hasField, field, setField, properties, compare, and enum reflection. Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. From the 2026-11-29 compiler review.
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
		t("type", () -> {
			var s = new Sub();
			p(Type.getClassName(Type.getClass(s)));
			p(Type.getClassName(Type.getSuperClass(Type.getClass(s))));
			p(Type.getClass("s") == String);
			p(Type.getClassName(String));
			p(Type.getClassName(Array));
			p(Type.getClass(1) == null);
			p(Type.resolveClass("Sub") == Sub);
			p(Type.resolveClass("Nope"));
			p(Type.getEnumName(E));
			p(Type.resolveEnum("E") == E);
			p(Type.getEnum(A) == E);
			p(Type.getClassName(Type.getClass(new Gen(1))));
			p(Type.getSuperClass(Base));
		});
		t("create", () -> {
			var s:Sub = Type.createInstance(Sub, []);
			p(s.y);
			var g:Gen<Int> = Type.createInstance(Gen, [7]);
			p(g.get());
			var e:Base = Type.createEmptyInstance(Base);
			p(e != null);
			p(Std.isOfType(e, Base));
		});
		t("reflect", () -> {
			var s = new Sub();
			p(Reflect.field(s, "x"));
			p(Reflect.field(s, "y"));
			p(Reflect.field(s, "zz"));
			Reflect.setField(s, "x", 9);
			p(s.x);
			p(Reflect.hasField(s, "x"));
			p(Reflect.isFunction(Reflect.field(s, "over")));
			p(Reflect.callMethod(s, Reflect.field(s, "over"), []));
			p(Reflect.field(Base, "st"));
			p(Reflect.callMethod(Base, Reflect.field(Base, "sm"), [1]));
			p(Reflect.isObject(s));
			p(Reflect.isObject(1));
			p(Reflect.isObject({}));
			p(Reflect.isObject("s"));
			p(Reflect.isFunction(Main.main));
			p(Reflect.isEnumValue(A));
			p(Reflect.isEnumValue(1));
		});
		t("prop", () -> {
			var o = new Prop();
			p(o.v);
			o.v = 5;
			p(o.v);
			p(Reflect.getProperty(o, "v"));
			Reflect.setProperty(o, "v", 7);
			p(o.v);
			p(Reflect.field(o, "_v"));
			p(o.ro + o.nv);
			var d:Dynamic = o;
			p(d.ro);
		});
		t("compare", () -> {
			p(Reflect.compare(1, 2));
			p(Reflect.compare(2, 1));
			p(Reflect.compare(1, 1));
			p(Reflect.compare("a", "b"));
			p(Reflect.compare(1.5, 1));
			p(Reflect.compare(null, null));
			var f = Main.main;
			p(Reflect.compareMethods(f, Main.main));
			var s = new Sub();
			p(Reflect.compareMethods(s.over, s.over));
			p(Reflect.compareMethods(s.over, new Sub().over));
		});
		t("enum", () -> {
			p(Type.enumEq(B(1, "a"), B(1, "a")));
			p(A == A);
			var d1:Dynamic = A;
			p(d1 == A);
			p(Type.enumEq(A, null));
			p(Type.enumParameters(B(1, "a")));
			p(Type.enumConstructor(A));
			p(Type.enumIndex(B(0, "")));
			p(Type.createEnum(E, "A") == A);
			p(Type.getEnumConstructs(E));
			p(Reflect.isEnumValue(B(1, "x")));
			var arr = [A, B(1, "q")];
			p(arr.indexOf(A));
			p(arr.contains(A));
		});
		t("makevarargs", () -> {
			var f = Reflect.makeVarArgs(args -> args.length);
			p(f(1, 2, 3));
		});
		t("stdis", () -> {
			var x:Dynamic = new Sub();
			p(Std.isOfType(x, Base));
			p(Std.isOfType(A, E));
			p(Std.isOfType(1, E));
			p((x is Sub));
			p(Type.getClass(x) == Sub);
			p(Type.getClass(x) == Base);
		});
	}
}
