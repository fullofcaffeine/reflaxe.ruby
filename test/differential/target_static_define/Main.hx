// The two places where the `static` platform flag of the Ruby build shows at run time. Haxe
// 4.3 gives a custom target no way to clear the flag, so this difference is intentional; see
// docs/profiles.md#null-and-basic-types.
// 1. `#if static` is true. The interpreter is a dynamic target, where it is false.
// 2. Haxe inlines a function with an Int, Float, or Bool parameter default without the null
//    test that a dynamic target gets, so a null argument is not replaced by the default.
// All other lines match: an Int, Float, or Bool that has no value is null, as on the
// interpreter. The fixture null_basic_type_values checks that value model in full.
// From the 2026-11-29 compiler review (COR-17, bead haxe_ruby-jlqg.18).
class C {
	public var i:Int;
	public var f:Float;
	public var b:Bool;

	public static var si:Int;

	public function new() {}
}

class Main {
	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function plainDefault(x:Int = 7):Int
		return x;

	static inline function inlineDefault(x:Int = 7):Int
		return x;

	static function main() {
		var c = new C();
		p(c.i);
		p(c.f);
		p(c.b);
		p(C.si);
		var a:Array<Int> = [];
		var x:Int = a[0];
		p(x);
		var m = new Map<String, Int>();
		var y:Int = m["k"];
		p(y);
		var n:Null<Int> = null;
		p(plainDefault(n));
		p(inlineDefault());
		p(inlineDefault(2));
		// The interpreter gives 7 for these two lines; the Ruby build gives null.
		p(inlineDefault(n));
		p(inlineDefault(a[0]));
		#if static
		p("static");
		#else
		p("dynamic");
		#end
	}
}
