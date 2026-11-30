// Area fixture: classes: static initialization, inheritance, interfaces, properties, enum abstracts, generics, inline, toString, and final. Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. From the 2026-11-29 compiler review.
class Log {
	public static var l:Array<String> = [];

	public static function add(s:String):Int {
		l.push(s);
		return l.length;
	}
}

class S1 {
	public static var a:Int = Log.add("S1.a");
	public static var b:Int = 11;
	public static var c = {
		Log.add("S1.c");
		3;
	};
}

class S2 {
	public static var x:Int = Log.add("S2.x") * 10;

	static function __init__() {}
}

class S3 {
	public static var later:Array<Int> = [2, 11];
	public static inline var K = 5;
	public static final F = K * 2;
}

class Animal {
	public var name:String;
	public var legs:Int = 4;

	var log:Array<String>;

	public function new(name:String, legs:Int = 4) {
		log = [];
		this.name = name;
		this.legs = legs;
		init();
	}

	function init() {
		log.push("Animal.init");
	}

	public function speak():String
		return "...";

	public function desc():String
		return name + " says " + speak() + " on " + legs;

	public function getLog()
		return log.join(",");

	public static function make(n:String):Animal
		return new Animal(n);
}

class Dog extends Animal {
	var tricks:Array<String> = ["sit"];

	public function new(name:String) {
		super(name);
		log.push("Dog.new" + tricks.length);
	}

	override function init() {
		super.init();
		log.push("Dog.init" + (tricks == null ? "null" : "set"));
	}

	override public function speak():String
		return "woof";

	override public function desc():String
		return "Dog:" + super.desc();
}

class Puppy extends Dog {
	public function new() {
		super("pup");
		legs = 3;
	}

	override public function speak():String
		return super.speak() + "!";
}

interface Shape {
	function area():Float;
	var name(default, null):String;
}

interface Named {
	function label():String;
}

class Sq implements Shape implements Named {
	public var name(default, null):String = "sq";

	var s:Float;

	public function new(s:Float)
		this.s = s;

	public function area():Float
		return s * s;

	public function label():String
		return name + area();
}

class P {
	public var x(get, set):Int;

	var _x:Int = 0;

	public var log = "";

	function get_x():Int {
		log += "g";
		return _x;
	}

	function set_x(v:Int):Int {
		log += "s";
		_x = v * 2;
		return _x;
	}

	public var y(default, set):Int = 1;

	function set_y(v) {
		log += "y";
		return y = v + 1;
	}

	public var z(get, never):String;

	function get_z()
		return "z" + _x;

	public static var sp(get, set):Int;
	static var _sp = 10;

	static function get_sp()
		return _sp + 1;

	static function set_sp(v)
		return _sp = v;

	public function new() {}
}

abstract Vec2(Array<Float>) {
	public inline function new(x:Float, y:Float)
		this = [x, y];

	public var x(get, never):Float;

	inline function get_x()
		return this[0];

	public var y(get, never):Float;

	inline function get_y()
		return this[1];

	@:op(A + B) public static function add(a:Vec2, b:Vec2):Vec2
		return new Vec2(a.x + b.x, a.y + b.y);

	@:op(A * B) public static function scale(a:Vec2, k:Float):Vec2
		return new Vec2(a.x * k, a.y * k);

	@:op(A == B) public static function eq(a:Vec2, b:Vec2):Bool
		return a.x == b.x && a.y == b.y;

	@:op(-A) public static function neg(a:Vec2):Vec2
		return new Vec2(-a.x, -a.y);

	@:op(A += B) public function addAssign(b:Vec2):Vec2 {
		this[0] += b.x;
		this[1] += b.y;
		return cast this;
	}

	@:from public static function fromInt(i:Int):Vec2
		return new Vec2(i, i);

	@:to public function toStr():String
		return '(${x},${y})';
}

abstract Meters(Float) from Float to Float {
	@:op(A + B) static function add(a:Meters, b:Meters):Meters;

	@:op(A > B) static function gt(a:Meters, b:Meters):Bool;

	public function km():Float
		return this / 1000;
}

enum abstract Color(Int) {
	var Red = 1;
	var Green = 2;

	public function name():String
		return switch (cast this : Color) {
			case Red: "red";
			case Green: "green";
		}
}

enum abstract Mode(String) to String {
	var On = "on";
	var Off = "off";
}

class Box<T> {
	public var v:T;

	public function new(v:T)
		this.v = v;

	public function map<U>(f:T->U):Box<U>
		return new Box(f(v));

	public static function of<T>(v:T):Box<T>
		return new Box(v);
}

class Stack<T:{function toString():String;}> {
	var items:Array<T> = [];

	public function new() {}

	public function push(t:T)
		items.push(t);

	public function show()
		return [for (i in items) i.toString()].join(",");
}

class Str {
	var s:String;

	public function new(s)
		this.s = s;

	public function toString()
		return "<" + s + ">";
}

class Counter {
	static var count = 0;

	public var id:Int;

	public function new() {
		id = ++count;
	}

	public static function total()
		return count;
}

class Chain {
	var v = 0;

	public function new() {}

	public function add(n:Int):Chain {
		v += n;
		return this;
	}

	public function get()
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

	static inline function sq(x:Int):Int
		return x * x;

	static inline function twice(f:Void->Int):Int
		return f() + f();

	static function main() {
		t("static-init", () -> {
			p(S3.later);
			p(S1.a + "," + S1.b + "," + S1.c + "," + S2.x);
			p(Log.l);
			p(S3.K + S3.F);
		});
		t("inherit", () -> {
			var a = new Animal("cat");
			p(a.desc());
			p(a.getLog());
			var d = new Dog("rex");
			p(d.desc());
			p(d.getLog());
			var pp = new Puppy();
			p(pp.desc());
			p(pp.getLog());
			var arr:Array<Animal> = [a, d, pp];
			p([for (x in arr) x.speak()]);
			p(Animal.make("m").name);
			p(new Animal("bird", 2).legs);
		});
		t("iface", () -> {
			var s:Shape = new Sq(2);
			p(s.area());
			p(s.name);
			var n:Named = cast s;
			p(n.label());
			p(Std.isOfType(s, Named));
		});
		t("prop", () -> {
			var o = new P();
			o.x = 5;
			p(o.x);
			var r = (o.x = 7);
			p(r);
			o.x += 1;
			p(o.x);
			p(o.log);
			o.y = 5;
			p(o.y);
			p(o.z);
			P.sp = 3;
			p(P.sp);
			P.sp += 2;
			p(P.sp);
			var q = o.y = 9;
			p(q);
		});
		t("enumabs", () -> {
			var c = Red;
			p(c.name());
			p(Green.name());
			p(c == Red);
			p(cast(c, Int) + 1);
			var m:Mode = On;
			var s:String = m;
			p(s + m);
			p(switch (m) {
				case On: 1;
				case Off: 0;
			});
		});
		t("generic", () -> {
			var b = new Box(3);
			p(b.map(x -> x * 2).v);
			p(b.map(x -> "s" + x).v);
			p(Box.of("q").v);
			var st = new Stack<Str>();
			st.push(new Str("a"));
			st.push(new Str("b"));
			p(st.show());
		});
		t("inline", () -> {
			var i = 2;
			p(sq(i++));
			p(i);
			var n = 0;
			p(twice(() -> ++n));
			p(sq(sq(2)));
		});
		t("counter", () -> {
			var a = new Counter();
			var b = new Counter();
			p(a.id + "," + b.id + "," + Counter.total());
			p(new Chain().add(1).add(2).add(3).get());
		});
		t("tostring", () -> {
			p(new Str("x"));
			p("" + new Str("y"));
			p('${new Str("z")}');
			p([new Str("w")]);
			var d:Dynamic = new Str("d");
			p(d + "!");
		});
		t("super-field", () -> {
			var k = new Kid();
			p(k.v);
			p(k.show());
		});
		t("static-inherit", () -> {
			p(Par.sf());
			p(Par.sval);
			Par.sval = 9;
			p(Par.sval);
		});
		t("final", () -> {
			var k = new Fin(3);
			p(k.a + k.b);
		});
	}
}

class Fin {
	public final a:Int;
	public final b:Int = 10;

	public function new(a)
		this.a = a;
}

class FnHolder {
	public var cb:Int->Int = x -> x + 1;

	public static var scb:Int->Int = x -> x * 3;

	public function new() {}

	public dynamic function dyn(x:Int):Int
		return x + 10;
}

class Par {
	public var v:Int = 1;

	public static var sval = 4;

	public function new() {}

	public function show():String
		return "par" + v;

	public static function sf()
		return "sf";
}

class Kid extends Par {
	public function new() {
		super();
		v = 2;
	}

	override public function show():String
		return "kid" + super.show();
}
