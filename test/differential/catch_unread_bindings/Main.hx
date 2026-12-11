// Checks catch arms whose body does not read the caught variable. The compiler binds nothing
// for such an arm, and it names the value that a thrown non-exception carries only when a type
// test or more than one binding reads it. Each case prints which arm ran, so a dropped binding
// that was still needed, or a test that reads the wrong value, shows up. For bead haxe_ruby-d4ue.4.
class MyError extends haxe.Exception {}
class OtherError extends haxe.Exception {}

class Main {
	static function fail(kind:Int):Int {
		switch (kind) {
			case 0:
				throw "text";
			case 1:
				throw 42;
			case 2:
				throw new MyError("mine");
			case 3:
				throw new OtherError("other");
			case _:
				return kind;
		}
	}

	static function anyUnread(kind:Int):String {
		try {
			return "ok " + fail(kind);
		} catch (_:Dynamic) {
			return "any";
		}
	}

	static function namedUnread(kind:Int):String {
		try {
			return "ok " + fail(kind);
		} catch (e:Dynamic) {
			return "named";
		}
	}

	static function namedRead(kind:Int):String {
		try {
			return "ok " + fail(kind);
		} catch (e:Dynamic) {
			return "read " + Std.string(e);
		}
	}

	// Typed arms that do not read their variable still test the carried value.
	static function typedUnread(kind:Int):String {
		try {
			return "ok " + fail(kind);
		} catch (e:String) {
			return "string";
		} catch (e:Int) {
			return "int";
		} catch (e:MyError) {
			return "mine";
		} catch (_:Dynamic) {
			return "rest";
		}
	}

	// One typed arm reads its variable, the next does not.
	static function typedMixed(kind:Int):String {
		try {
			return "ok " + fail(kind);
		} catch (e:Int) {
			return "int " + (e + 1);
		} catch (e:String) {
			return "string";
		} catch (e:haxe.Exception) {
			return "exception " + e.message;
		}
	}

	// A leading run of exception subclasses becomes Ruby rescue clauses.
	static function subclassUnread(kind:Int):String {
		try {
			return "ok " + fail(kind);
		} catch (e:MyError) {
			return "mine";
		} catch (e:OtherError) {
			return "other " + e.message;
		} catch (e:Dynamic) {
			return "rest " + Std.string(e);
		}
	}

	static function exceptionUnread(kind:Int):String {
		try {
			return "ok " + fail(kind);
		} catch (e:haxe.Exception) {
			return "exception";
		}
	}

	// The variable is read only inside a closure.
	static function closureRead(kind:Int):String {
		try {
			return "ok " + fail(kind);
		} catch (e:Dynamic) {
			var show = () -> "closure " + Std.string(e);
			return show();
		}
	}

	// An arm that does not match rethrows the original value to the outer try.
	static function rethrown(kind:Int):String {
		try {
			try {
				return "ok " + fail(kind);
			} catch (e:Int) {
				return "inner int";
			}
		} catch (e:Dynamic) {
			return "outer " + Std.string(e);
		}
	}

	// An unread arm that throws a new value.
	static function throwAgain(kind:Int):String {
		try {
			try {
				return "ok " + fail(kind);
			} catch (_:Dynamic) {
				throw "again";
			}
		} catch (e:String) {
			return "outer " + e;
		}
	}

	static function valuePosition(kind:Int):String {
		var result = try fail(kind) catch (_:Dynamic) -1;
		var typed = try fail(kind) catch (e:String) -2 catch (e:Int) e;
		return result + " " + typed;
	}

	static function main() {
		for (kind in [0, 1, 2, 3, 4]) {
			Sys.println(kind + ": " + [
				anyUnread(kind),
				namedUnread(kind),
				namedRead(kind == 2 || kind == 3 ? 4 : kind),
				typedUnread(kind),
				typedMixed(kind),
				subclassUnread(kind == 2 || kind == 3 ? kind : 1),
				exceptionUnread(kind),
				closureRead(kind == 2 || kind == 3 ? 4 : kind),
				rethrown(kind == 2 || kind == 3 ? 4 : kind),
				throwAgain(kind)
			].join(" | "));
		}
		Sys.println(valuePosition(1) + " / " + valuePosition(4));
	}
}
