// Checks that `==`, indexOf, contains, and remove compare arrays and structures by identity,
// not by value. From the 2026-11-29 compiler review.
class Base {
	public function new() {}
}

class Sub extends Base {
	public var y = "y";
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

	static function ret(n:Int):Int {
		return n;
	}

	static function main() {
		t("arr-eq", () -> {
			var a = [1];
			var b = [1];
			p(a == b);
			p([a].indexOf(b));
			p([[1]].contains([1]));
			var x = [a];
			p(x.remove(b));
			var o1 = {v: 1};
			var o2 = {v: 1};
			p(o1 == o2);
			p([o1].indexOf(o2));
		});
	}
}
