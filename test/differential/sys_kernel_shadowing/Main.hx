// Checks that Sys.print, Sys.println, Sys.exit and throw keep their meaning inside a class that declares a member named print, puts, exit or raise. A bare Ruby print(...) or raise there would call the
// member of the class: Sys.print inside Printer.print recursed until SystemStackError. Covers static and instance members, a subclass, a closure, and a rethrow from a catch that does not match. From
// haxe_ruby-jlqg.22.
class Printer {
	public static function print(s:String):Void {
		Sys.print("[" + s + "]");
	}

	public static function puts(s:String):Void {
		Sys.println("<" + s + ">");
	}

	public static function exit(code:Int):Void {
		Sys.println("exit asked " + code);
		if (code > 100) {
			Sys.exit(code);
		}
	}

	public static function raise(s:String):String {
		try {
			throw "boom " + s;
		} catch (e:String) {
			return "caught " + e;
		}
	}

	public static function rethrow(n:Int):String {
		try {
			try {
				if (n > 0) {
					throw "text " + n;
				}
				throw n;
			} catch (e:Int) {
				return "int " + e;
			}
		} catch (e:Dynamic) {
			return "outer " + Std.string(e);
		}
	}
}

class Inst {
	var tag:String;

	public function new(tag:String) {
		this.tag = tag;
	}

	public function print(s:String):Void {
		Sys.print(tag + "[" + s + "]");
	}

	public function puts(s:String):Void {
		Sys.println(tag + "<" + s + ">");
	}

	public function exit(code:Int):Void {
		Sys.println(tag + " exit " + code);
	}

	public function raise(s:String):String {
		var thrower = () -> {
			throw tag + " boom " + s;
		};
		try {
			thrower();
			return "not thrown";
		} catch (e:Dynamic) {
			return "caught " + Std.string(e);
		}
	}
}

class Sub extends Inst {
	public function report(n:Int):String {
		Sys.print("sub ");
		Sys.println("line " + n);
		try {
			if (n > 0) {
				throw "sub " + n;
			}
			return "none";
		} catch (e:String) {
			return "sub caught " + e;
		}
	}
}

class Main {
	static function ret(n:Int):Int {
		return n;
	}

	static function print(s:String):Void {
		Sys.print("main:" + s);
	}

	static function main() {
		var n = ret(3);
		Printer.print("a" + n);
		Printer.puts("b" + n);
		Printer.exit(n);
		Sys.println(Printer.raise("x" + n));
		Sys.println(Printer.rethrow(n));
		Sys.println(Printer.rethrow(n - 3));
		var inst = new Inst("i" + n);
		inst.print("q");
		inst.puts("r");
		inst.exit(n + 1);
		Sys.println(inst.raise("y"));
		var sub = new Sub("s" + n);
		Sys.println(sub.report(n));
		Sys.println(sub.report(n - 3));
		print("z" + n + "\n");
		Printer.exit(n + 100);
		Sys.println("not reached");
	}
}
