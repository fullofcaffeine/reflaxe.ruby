// Checks the `static` compiler define against the behavior of basic types. The interpreter
// is a dynamic target: an Int, Float, or Bool that has no value is null, and `#if static` is false.
// From the 2026-11-29 compiler review.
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
		#if static p("static"); #else p("dynamic"); #end
	}
}
