// One case from the map area that does not match the interpreter today: the text of a Map
// (`[a => 1]` on the interpreter, Ruby's Hash inspect text here). From the 2026-11-29 compiler review.
import haxe.ds.StringMap;
import haxe.ds.IntMap;
import haxe.ds.ObjectMap;
import haxe.ds.EnumValueMap;

enum K {
	A;
	B(i:Int);
}

class O {
	public var n:Int;

	public function new(n)
		this.n = n;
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
		t("tostr", () -> {
			var m = ["a" => 1];
			p(m.toString());
			p(Std.string(m));
			var im = [1 => "x"];
			p(im.toString());
			var e = new Map<String, Int>();
			p(e.toString());
			p("" + m);
			p([m]);
		});
	}
}
