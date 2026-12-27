// An enum constructor as a function value, not as a call. In 1.x the generated Ruby
// called it without arguments and raised ArgumentError (haxe_ruby-fj0j.26).
enum C {
	Red;
	Class(x:Int);
	Pair(a:Int, ?b:String);
}

class Main {
	static function mk(f:Int->C):C
		return f(5);

	static function main() {
		Sys.println(Std.string([1, 2].map(Class)));
		var f = Class;
		Sys.println(Std.string(f(3)));
		Sys.println(Std.string(mk(Class)));
		Sys.println(Std.string(mk(C.Class)));
		var p:Int->?String->C = Pair;
		Sys.println(Std.string(p(3, "x")));
		var o = {make: Class};
		Sys.println(Std.string(o.make(4)));
	}
}
