// Int, Float, and Bool without a value. Haxe types the Ruby build with the rules of a static
// target (`#if static` is true), but the values are those of a dynamic target, as on the
// interpreter: a field without an initializer, a read past the end of an Array, a missing Map
// key, and a null Null<T> that goes into a T are all null, not 0, 0.0, or false. A parameter
// default replaces a null argument. See docs/profiles.md#null-and-basic-types; the fixture
// target_static_define holds the two lines that differ. Bead haxe_ruby-jlqg.18.
class A {
	public var x:Int;
	public var label:String;

	public function new(x:Int = 3, label:String = "a") {
		this.x = x;
		this.label = label;
	}
}

// B takes the constructor of A, with its defaults.
class B extends A {}

class Flags {
	public var on:Bool;
	public var ratio:Float;
	public var count:Int;
	public var maybe:Null<Int>;

	public static var total:Int;
	public static var ready:Bool;
	public static var scale:Float;

	public function new() {}
}

class Main {
	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function withDefault(x:Int = 5):Int
		return x;

	static function floatDefault(x:Float = 1.5):Float
		return x;

	static function boolDefault(x:Bool = true):Bool
		return x;

	static function optional(?x:Int):String
		return x == null ? "none" : "some " + x;

	static function main() {
		// Fields without an initializer.
		var f = new Flags();
		p(f.on);
		p(f.ratio);
		p(f.count);
		p(f.maybe);
		p(Flags.total);
		p(Flags.ready);
		p(Flags.scale);
		p(f.on ? "on" : "off");
		p(f.count == 0);
		p(f.ratio == 0.0);
		p(f.on == false);
		p("count=" + f.count);
		p('on=${f.on}');
		f.count = 2;
		f.on = true;
		p(f.count + 1);
		p(f.on);

		// A null Null<T> that goes into a T keeps null.
		var n:Null<Int> = null;
		var nb:Null<Bool> = null;
		var nf:Null<Float> = null;
		var i:Int = n;
		p(i);
		p("i=" + i);
		var b:Bool = nb;
		p(b);
		var fl:Float = nf;
		p(fl);
		var back:Null<Int> = i;
		p(back == null);

		// A parameter default replaces a missing argument and a null argument.
		p(withDefault());
		p(withDefault(n));
		p(withDefault(2));
		p(floatDefault());
		p(floatDefault(nf));
		p(boolDefault());
		p(boolDefault(nb));
		p(boolDefault(false));
		p(optional());
		p(optional(n));
		p(optional(4));
		var b0 = new B();
		p(b0.x);
		p(b0.label);
		var b1 = new B(n);
		p(b1.x);

		// Reads that find no element.
		var a:Array<Int> = [1];
		var past:Int = a[3];
		p(past);
		p(past == 0);
		var bs:Array<Bool> = [];
		p(bs[0]);
		var fs:Array<Float> = [];
		p(fs[2]);
		p(a.pop());
		p(a.pop());
		p(a.shift());
		var m = new Map<Int, Bool>();
		var miss:Bool = m[1];
		p(miss);
		var sm = new Map<String, Int>();
		var count:Int = sm["k"];
		p(count);

		// Null<T> keeps its tests.
		switch (n) {
			case null:
				p("null case");
			case v:
				p("value " + v);
		}
		p(n == null);
		p(n ?? 9);
		var d:Dynamic = null;
		var di:Int = d;
		p(di);
	}
}
