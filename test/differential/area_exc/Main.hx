// Area fixture: exceptions: throw and catch by type, finally-style cleanup, try as a value, nesting,
// subclasses of haxe.Exception, ValueException, `native`, `previous`, rethrow, toString, and `stack`.
// Each case here matches the interpreter under both profiles, so the fixture protects them all
// against a regression. From the 2026-11-29 compiler review.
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
		t("fin", () -> {
			Sys.println(fin(0));
			Sys.println(fin(1));
			Sys.println(fin(99));
		});
		t("val", () -> {
			var v = try thrower(99) catch (e:Dynamic) -1;
			var w = try thrower(0) catch (e:String) e.length catch (e:Dynamic) -1;
			Sys.println('$v $w');
		});
		t("valblock", () -> {
			var v = 1 + (try {
				var q = thrower(50);
				q * 2;
			} catch (e:Dynamic) {
				0;
			});
			Sys.println(v);
		});
		t("rethrowdyn", () -> {
			try {
				try
					thrower(0)
				catch (e:Dynamic) {
					throw e;
				}
			} catch (e:String) {
				Sys.println("re " + e);
			}
		});
		t("rethrowexc", () -> {
			try {
				try
					thrower(0)
				catch (e:Exception) {
					throw e;
				}
			} catch (e:String) {
				Sys.println("re " + e);
			}
		});
		t("map", () -> {
			try {
				[1, 2, 3].map(x -> {
					if (x == 2)
						throw "two";
					return x;
				});
			} catch (e:String)
				Sys.println("map " + e);
		});
		t("uncaught-type", () -> {
			try {
				try
					thrower(0)
				catch (e:Int)
					Sys.println("wrong");
			} catch (e:String)
				Sys.println("right " + e);
		});
		t("native-nil", () -> {
			var s:String = null;
			try {
				Sys.println(s.length);
			} catch (e:Dynamic) {
				Sys.println("caught null access");
			}
		});
		t("native-arr", () -> {
			var d:Dynamic = 5;
			try {
				d.foo();
				Sys.println("no");
			} catch (e:Dynamic) {
				Sys.println("caught dyn call");
			}
		});
		t("native-exc", () -> {
			var d:Dynamic = null;
			try {
				d.foo();
				Sys.println("no");
			} catch (e:Exception) {
				Sys.println("caught as Exception");
			}
		});
		t("loop", () -> {
			var n = 0;
			for (i in 0...5) {
				try {
					if (i % 2 == 0)
						throw i;
					n += 100;
				} catch (e:Int) {
					n += e;
				}
			}
			Sys.println(n);
		});
		t("return-in-try", () -> {
			function f(k) {
				try {
					return thrower(k);
				} catch (e:Dynamic) {
					return -5;
				}
			}
			Sys.println(f(0) + f(33));
		});
		t("nested-fn", () -> {
			function f() {
				try {
					throw "a";
				} catch (e:String) {
					try {
						throw "b";
					} catch (e2:String) {
						return e + e2;
					}
				}
				return "none";
			}
			Sys.println(f());
		});
		t("caught-val", () -> {
			var e = "outer";
			try
				throw "inner"
			catch (e:String) {
				Sys.println(e);
			}
			Sys.println(e);
		});
		t("null-throw", () -> {
			try {
				throw null;
			} catch (e:Dynamic) {
				Sys.println("null thrown: " + (e == null));
			}
		});
		t("enum-throw", () -> {
			try
				throw Bad("x")
			catch (e:Err)
				switch (e) {
					case Bad(s): Sys.println("bad " + s);
					case Worse:
				}
		});
		t("iface", () -> {
			try
				throw new Plain(3)
			catch (e:Dynamic) {
				Sys.println(Std.isOfType(e, Plain));
				Sys.println((e : Plain).v);
			}
		});
		// Case 9 (a thrown anonymous structure) is in area_exc_gaps.
		t("classify", () -> for (k in 0...12)
			if (k != 9)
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
