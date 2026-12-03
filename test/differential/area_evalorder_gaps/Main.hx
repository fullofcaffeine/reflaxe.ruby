// The one assignment shape where the compiled Ruby and the interpreter evaluate operands
// in a different order, on purpose. In `mk("A").x = mk("B").x + f("C", 1)` Ruby evaluates the
// target object first (A B C), as it does for every assignment. The interpreter moves the
// operands of the right-side operator into temporaries ahead of the statement (B C A).
// Haxe does not specify this order and its targets do not agree on it; see
// docs/profiles.md, "Assignment Evaluation Order". From the 2026-11-29 compiler review.
class P {
	public var x:Int;
	public var arr:Array<Int>;

	public function new() {
		x = 0;
		arr = [1, 2, 3];
	}

	public function m(a:Int, b:Int, c:Int):String
		return a + "," + b + "," + c;
}

class Main {
	static var log:Array<String> = [];

	static function f(s:String, v:Int):Int {
		log.push(s);
		return v;
	}

	static function g(a:Int, b:Int, c:Int):Int
		return a * 100 + b * 10 + c;

	static function flush(tag:String) {
		Sys.println(tag + ": " + log.join(" "));
		log = [];
	}

	static function getP(p:P):P {
		log.push("getP");
		return p;
	}

	static function main() {
		var i = 0;
		i = 5;
		i = 1;
		var a = [10, 20, 30];
		i = 0;
		a = [10, 20, 30];
		i = 0;
		var p = new P();
		var x = 1;
		var m = new Map<String, Int>();
		var n = new P();
		function mk(tag:String):P {
			log.push(tag);
			return n;
		}
		mk("A").x = mk("B").x + f("C", 1);
		flush("fld2");
	}
}
