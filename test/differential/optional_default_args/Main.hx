// Checks optional and default arguments against the interpreter: static and instance methods,
// constructors, an interface implementation and an override, local named functions, function
// expressions and arrow functions, a method or local function called through a Dynamic value with
// fewer arguments, an explicit null passed to a default argument, skipped middle arguments, and
// haxe.Rest after a default argument. The values come from runtime calls, so Haxe cannot fold
// them. From the 2026-11-29 compiler review (COR-7).
interface Shape {
	function area(scale:Float = 2.0, ?label:String):String;
}

class Sq implements Shape {
	var side:Float;

	public function new(side:Float = 1.25) {
		this.side = side;
	}

	public function area(scale:Float = 2.0, ?label:String):String
		return (label == null ? "sq" : label) + ":" + (side * scale);

	public function inst(a:Int, ?b:Int = 3, c:String = "c", ?d:Bool):String
		return '$a $b $c $d';
}

class Sub extends Sq {
	public function new(?side:Float) {
		super(side);
	}

	override public function inst(a:Int, ?b:Int = 4, c:String = "sub", ?d:Bool):String
		return "sub " + super.inst(a, b, c, d);
}

class Main {
	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	// A mutable static, so the values below are not compile-time constants.
	static var seed:Array<Int> = [1];

	static function nint():Null<Int>
		return seed.length > 5 ? 1 : null;

	static function nstr():Null<String>
		return seed.length > 5 ? "set" : null;

	static function one():Int
		return seed.length;

	static function st(a:Int = 1, b:Float = 2.5, c:Bool = true, d:String = "s"):String
		return '$a $b $c $d';

	static function nullable(?a:Int = 5, ?b:String = "dflt", ?c:Bool = true):String
		return '$a $b $c';

	static function rest(a:Int = 10, ...r:Int):String
		return a + ":" + r.toArray().join(",");

	static function main() {
		var n = nint();
		var c:Null<Bool> = null;
		var f:Null<Float> = null;

		// Static method: omitted, explicit null, runtime null, skipped middle.
		p(st());
		p(st(one()));
		p(st(one(), f, c));
		p(st(one(), 4.5, false, "x"));
		p(st(4.5));
		p(st("only"));
		p(st(false, "x"));
		p(nullable());
		p(nullable(null, null, null));
		p(nullable(n, nstr(), c));
		p(nullable(one(), "x", false));
		p(nullable("skip"));
		p(nullable(false));

		// Static method called through a Dynamic value.
		var d:Dynamic = st;
		p(d());
		p(d(5, null, false));
		p(d(null, null, null, "last"));

		// Local named function.
		function loc(a:Int, ?b:Int = 3, c:Int = 4)
			return a + b * c;
		p(loc(one()));
		p(loc(one(), n));
		p(loc(one(), n, 6));
		p(loc(one(), 6));
		function optOnly(?s:String)
			return s == null ? "none" : s;
		p(optOnly());
		p(optOnly(nstr()));
		p(optOnly("x"));
		function boolDefault(flag:Bool = false, k:Float = 0.5, ?tag:String = "t")
			return '$flag $k $tag';
		p(boolDefault());
		p(boolDefault(true));
		p(boolDefault(c, f, nstr()));
		p(boolDefault("tagged"));
		function rec(n:Int, acc:Int = 0):Int
			return n == 0 ? acc : rec(n - 1, acc + n);
		p(rec(one() + 3));
		var ld:Dynamic = loc;
		p(ld(2));
		p(ld(2, null, null));
		p(ld(2, 5));

		// Function expressions and arrow functions.
		var add = function(a:Int, ?b:Int = 5) return a + b;
		p(add(one()));
		p(add(one(), 2));
		p(add(one(), n));
		var lam = (x:Int, ?y:Int) -> y == null ? x : x + y;
		p(lam(one()));
		p(lam(one(), 2));
		var typed:?Int->String = function(?i:Int) return "h" + i;
		p(typed());
		p(typed(one()));
		var middle = function(a:Int, ?b:String, c:Int = 7, ?d:String) return '$a $b $c $d';
		p(middle(one()));
		p(middle(one(), "b"));
		p(middle(one(), 2));
		p(middle(one(), 2, "d"));
		p(middle(one(), "b", "d"));
		var leading = function(?a:Int, b:String) return '$a $b';
		p(leading("b"));
		p(leading(one(), "b"));
		function apply(g:?Int->Int)
			return g();
		p(apply(function(?x:Int) return x == null ? -1 : x));
		p(apply((?x:Int) -> x == null ? -2 : x * 2));
		var fns:Array<?Int->Int> = [(?x:Int) -> x == null ? 0 : x, function(?x:Int = 9) return x + 1];
		for (g in fns) {
			p(g());
			p(g(one()));
		}

		// Captured value next to a default.
		var base = one() * 10;
		var withCapture = function(step:Int = 2) return base + step;
		p(withCapture());
		p(withCapture(n));
		p(withCapture(5));

		// Instance method, interface implementation, override, constructor.
		var s:Shape = new Sq();
		p(s.area());
		p(s.area(3));
		p(s.area("lbl"));
		p(s.area(f, "z"));
		p(new Sq(one() * 0.75).area());
		p(new Sq(f).area());
		var sub = new Sub();
		p(sub.inst(one()));
		p(sub.inst(one(), "x"));
		p(sub.inst(one(), true));
		p(sub.inst(one(), n, null, false));
		p(new Sub(2.25).area(1));
		var base2:Sq = sub;
		p(base2.inst(one()));
		var mref = sub.inst;
		p(mref(7));
		p(mref(7, "y"));
		var dref:Dynamic = new Sq().inst;
		p(dref(8));
		p(dref(8, null, null, true));
		var bound = sub.inst.bind(_, _, "bound");
		p(bound(one(), n));

		// haxe.Rest after a default argument.
		p(rest());
		p(rest(one()));
		p(rest(one(), 2, 3));
		var localRest = function(a:Int = 20, ...r:Int) return a + ":" + r.toArray().join(",");
		p(localRest());
		p(localRest(n));
		p(localRest(one(), 2, 3));
		p(localRest(n, 4));
	}
}
