// Cases from the exceptions area that do not match the interpreter today:
// catch by class for a subclass of haxe.Exception with constructor arguments, the
// wrapper of a thrown non-exception value (ValueException, `native`, `previous`), a rethrow, a throw
// from a closure, Exception.toString, and `stack`.
// The exception_* fixtures hold a minimal program for each of these.
// Each case runs in a helper that catches an exception, so one failure does not hide the
// next case. From the 2026-11-29 compiler review.
import haxe.Exception;

class MyErr extends Exception {
	public var code:Int;

	public function new(m:String, c:Int) {
		super(m);
		code = c;
	}
}

class SubErr extends MyErr {}

class Plain {
	public var v:Int;

	public function new(v)
		this.v = v;
}

enum Err {
	Bad(s:String);
	Worse;
}

class Main {
	static function t(name:String, f:Void->Void) {
		try {
			f();
		} catch (e:Dynamic) {
			Sys.println(name + " EXC");
		}
	}

	static function thrower(k:Int):Int {
		switch (k) {
			case 0:
				throw "str";
			case 1:
				throw 42;
			case 2:
				throw new MyErr("my", 7);
			case 3:
				throw new SubErr("sub", 8);
			case 4:
				throw new Plain(5);
			case 5:
				throw Bad("b");
			case 6:
				throw 1.5;
			case 7:
				throw [1, 2];
			case 8:
				throw new Exception("base");
			case 9:
				throw {a: 1};
			case 10:
				throw true;
			default:
				return k;
		}
	}

	static function classify(k:Int):String {
		try {
			return "ok" + thrower(k);
		} catch (e:String)
			return "String:" + e
		catch (e:Int)
			return "Int:" + e
		catch (e:Float)
			return "Float:" + e
		catch (e:Bool)
			return "Bool:" + e
		catch (e:SubErr)
			return "SubErr:" + e.message + e.code
		catch (e:MyErr)
			return "MyErr:" + e.message + e.code
		catch (e:Plain)
			return "Plain:" + e.v
		catch (e:Err)
			return "Err:" + e
		catch (e:Array<Dynamic>)
			return "Array:" + e
		catch (e:Exception)
			return "Exception:" + e.message
		catch (e:Dynamic)
			return "Dynamic:" + Std.string(e);
	}

	static function fin(k:Int):String {
		var log = "";
		try {
			try {
				thrower(k);
				log += "noexc";
			} catch (e:String) {
				log += "catch;";
				throw "re" + e;
			}
		} catch (e:Dynamic) {
			log += "outer:" + Std.string(e);
		}
		return log;
	}

	static function main() {
		t("classify", () -> for (k in 0...12)
			Sys.println(classify(k)));
		t("wrap", () -> {
			try
				thrower(0)
			catch (e:Exception) {
				Sys.println(e.message);
				Sys.println(Std.isOfType(e, haxe.ValueException));
			}
		});
		t("wrap2", () -> {
			try
				thrower(1)
			catch (e:haxe.ValueException) {
				Sys.println(e.value);
			}
		});
		t("wrap3", () -> {
			try
				thrower(2)
			catch (e:Dynamic) {
				Sys.println(Std.isOfType(e, MyErr));
				Sys.println(e.code);
			}
		});
		t("rethrow", () -> {
			try {
				try
					thrower(2)
				catch (e:MyErr) {
					throw e;
				}
			} catch (e:MyErr) {
				Sys.println("re " + e.message + " " + e.code);
			}
		});
		t("closure", () -> {
			var f = () -> {
				throw new MyErr("in closure", 1);
			};
			try
				f()
			catch (e:MyErr)
				Sys.println(e.message);
		});
		t("prev", () -> {
			try {
				try
					thrower(0)
				catch (e:Exception)
					throw new Exception("outer", e);
			} catch (e:Exception) {
				Sys.println(e.message + " <- " + e.previous.message);
			}
		});
		t("tostring", () -> {
			Sys.println(Std.string(new MyErr("m", 1)));
			Sys.println(new Exception("x").toString());
			Sys.println(new Exception("x").message);
		});
		t("native", () -> {
			try
				thrower(0)
			catch (e:Exception) {
				Sys.println(Std.string(e.native));
			}
		});
		t("stack", () -> {
			try
				thrower(8)
			catch (e:Exception)
				Sys.println(e.stack != null);
		});
	}
}
