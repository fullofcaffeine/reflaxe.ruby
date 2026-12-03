// Checks the text of an anonymous structure (`{a: 1}`) from Std.string, concatenation, and
// inside an array. Each structure has one field: the interpreter prints the fields in the
// order of its own field table, which is not the order of the source (this target prints the
// fields in the order in which they were set). From the 2026-11-29 compiler review.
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
		t("anon-str", () -> {
			p({a: 1});
			p(Std.string({s: "x"}));
			p(Std.string({n: null}));
			p({f: 1.0});
			p({inner: {a: [1.5, null]}});
			p({});
			p("" + {f: 1.5});
			p([{a: 1}]);
		});
	}
}
