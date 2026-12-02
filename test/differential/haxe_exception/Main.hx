// Checks haxe.Exception as a real class: construction with a message, `previous`, and `native`;
// subclasses with their own fields, an overridden toString, an overridden message accessor, and
// super calls; catch by the exact class, by a parent class, by haxe.Exception, by Dynamic, and by
// the type of a thrown value that is not an exception; ValueException; Std.string; and a rethrow
// that keeps the same object. Each case here matches the interpreter under both profiles.
// Not here, because the text depends on the target: the content of `stack` and the stack lines
// in `details()` (only "`stack` is readable" is checked), and `catch (e:Dynamic)` of a ValueException
// that the program constructed itself (the interpreter binds the carrier, Ruby binds its value).
// Protects bead haxe_ruby-jlqg.6.
import haxe.Exception;
import haxe.ValueException;

class AppError extends Exception {
	public var code:Int;

	public function new(message:String, code:Int, ?previous:Exception) {
		super(message, previous);
		this.code = code;
	}
}

class NotFound extends AppError {
	public var path:String;

	public function new(path:String) {
		super("not found: " + path, 404);
		this.path = path;
	}

	override public function toString():String {
		return "NotFound(" + path + ")";
	}
}

class Loud extends Exception {
	override function get_message():String {
		return super.get_message().toUpperCase();
	}

	override public function toString():String {
		return "loud:" + super.toString();
	}
}

class Plain {
	public var v:Int;

	public function new(v:Int) {
		this.v = v;
	}

	public function toString():String {
		return "Plain(" + v + ")";
	}
}

enum Signal {
	Stop;
	Retry(n:Int);
}

class Main {
	static function thrower(kind:Int):Void {
		switch (kind) {
			case 0:
				throw new Exception("base");
			case 1:
				throw new AppError("app", 500);
			case 2:
				throw new NotFound("/x");
			case 3:
				throw "text";
			case 4:
				throw 42;
			case 5:
				throw new Plain(5);
			case 6:
				throw Retry(3);
			case 7:
				throw new ValueException("explicit");
			case 8:
				throw new Loud("quiet");
			case 9:
				throw 2.5;
			default:
		}
	}

	static function byClass(kind:Int):String {
		try {
			thrower(kind);
			return "none";
		} catch (e:NotFound) {
			return "NotFound " + e.message + " " + e.code + " " + e.path;
		} catch (e:AppError) {
			return "AppError " + e.message + " " + e.code;
		} catch (e:Loud) {
			return "Loud " + e.message + " " + e.toString();
		} catch (e:ValueException) {
			return "ValueException " + e.message + " " + Std.string(e.value);
		} catch (e:Exception) {
			return "Exception " + e.message;
		}
	}

	static function byValue(kind:Int):String {
		try {
			thrower(kind);
			return "none";
		} catch (e:String) {
			return "String " + e;
		} catch (e:Int) {
			return "Int " + e;
		} catch (e:Float) {
			return "Float " + e;
		} catch (e:Plain) {
			return "Plain " + e.v;
		} catch (e:Signal) {
			return "Signal " + e;
		} catch (e:AppError) {
			return "AppError " + e.code;
		} catch (e:Exception) {
			return "Exception " + e.message + " " + Std.isOfType(e, ValueException);
		}
	}

	static function byDynamic(kind:Int):String {
		try {
			thrower(kind);
			return "none";
		} catch (e:Dynamic) {
			return Std.string(e) + " " + Std.isOfType(e, Exception) + " " + Std.isOfType(e, ValueException) + " " + Std.isOfType(e, String);
		}
	}

	static function wrapped(kind:Int):String {
		try {
			thrower(kind);
			return "none";
		} catch (e:Exception) {
			var value = Std.isOfType(e, ValueException) ? Std.string((cast e : ValueException).value) : "-";
			return e.message
				+ "|"
				+ Std.string(e)
				+ "|"
				+ e.toString()
				+ "|"
				+ value
				+ "|"
				+ (e.previous == null)
				+ "|"
				+ (e.stack != null);
		}
	}

	static function main() {
		for (kind in 0...11) {
			Sys.println(kind + " class: " + byClass(kind));
			Sys.println(kind + " value: " + byValue(kind));
			if (kind != 7) {
				Sys.println(kind + " dynamic: " + byDynamic(kind));
			}
			Sys.println(kind + " wrapped: " + wrapped(kind));
		}

		// Construction without a throw.
		var inner = new Exception("inner");
		var outer = new AppError("outer", 1, inner);
		var top = new Exception("top", outer);
		Sys.println(inner.message + " " + (inner.previous == null) + " " + (inner.native == inner));
		Sys.println(outer.message + " " + outer.code + " " + (outer.previous == inner));
		Sys.println(top.previous.previous.message + " " + (top.previous.previous.previous == null));
		Sys.println(Std.string(top) + " " + Std.string(outer) + " " + new NotFound("/y"));
		Sys.println(Std.isOfType(outer, Exception) + " " + Std.isOfType(outer, AppError) + " " + Std.isOfType(inner, AppError));
		var withNative = new Exception("with native", null, "native value");
		Sys.println(Std.string(withNative.native));
		var carrier = new ValueException(Retry(1), inner);
		Sys.println(carrier.message + " " + Std.string(carrier.value) + " " + carrier.previous.message);

		// `previous` across a catch.
		try {
			try {
				thrower(3);
			} catch (e:Exception) {
				throw new AppError("failed", 2, e);
			}
		} catch (e:AppError) {
			Sys.println(e.message + " <- " + e.previous.message + " " + Std.isOfType(e.previous, ValueException));
		}

		// A rethrow keeps the same object, by its class and through haxe.Exception.
		var original = new NotFound("/z");
		try {
			try {
				throw original;
			} catch (e:AppError) {
				throw e;
			}
		} catch (e:Exception) {
			Sys.println("same " + (e == original));
		}
		try {
			try {
				throw original;
			} catch (e:Exception) {
				throw e;
			}
		} catch (e:NotFound) {
			Sys.println("same " + (e == original) + " " + e.path);
		}
		try {
			try {
				throw original;
			} catch (e:Dynamic) {
				throw e;
			}
		} catch (e:Dynamic) {
			Sys.println("same " + (e == original));
		}

		// A value that is not an exception comes back as the same value.
		try {
			try {
				thrower(3);
			} catch (e:Exception) {
				throw e;
			}
		} catch (e:String) {
			Sys.println("value again " + e);
		}

		// A catch that does not match lets the exception continue.
		try {
			try {
				thrower(1);
			} catch (e:NotFound) {
				Sys.println("wrong");
			} catch (e:String) {
				Sys.println("wrong");
			}
		} catch (e:AppError) {
			Sys.println("passed " + e.code);
		}

		// try as a value, and a throw from a closure.
		var fail = () -> {
			throw new AppError("closure", 9);
		};
		var text = try {
			fail();
			"none";
		} catch (e:AppError) {
			"closure " + e.code;
		}
		Sys.println(text);
	}
}
