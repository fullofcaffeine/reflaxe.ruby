// Language tour: typed exceptions (`FlowError` and `catchTypedError`).
// Compiler fixture: every other function here is a regression case for catch
// order, native Ruby errors and rethrow.
//
// Demonstrates: Haxe `throw`/`try`/`catch` lowering to Ruby exception control
// flow while preserving Haxe's typed catch value.
// Mistake prevented: a misspelled field on a rescued error.
// In plain Ruby (general knowledge): `error.kode` raises `NoMethodError`
// inside the rescue block, when that error path runs.
// Try it: in `catchTypedError`, change `error.code` to `error.kode`
// -> FlowError has no field kode (Suggestion: code)
// Type safety: the catch binding is declared as `String`, so downstream code
// sees a typed `message` instead of an untyped Ruby exception object.
// IntelliSense: editors should expose String members on `message`.
// Ruby output: structural `raise`/`begin`/`rescue`, ordered Haxe type checks,
// and the hxruby exception carrier only when Ruby needs one. A class that
// extends `haxe.Exception` is an ordinary Ruby error class: `FlowError` emits
// `class FlowError < HxException`, `raise FlowError.new(...)`, and
// `rescue FlowError => error`.
import haxe.Exception;
import ruby.StandardError;

/**
	Typed application error. Completion on a caught `FlowError` exposes `code`
	next to the inherited `message`, `previous`, and `native`.
**/
class FlowError extends Exception {
	public final code:Int;

	public function new(message:String, code:Int, ?previous:Exception) {
		super(message, previous);
		this.code = code;
	}
}

class Main {
	static var throwEvaluations:Int = 0;

	static function main():Void {
		try {
			fail();
			Sys.println("unreachable");
		} catch (message:String) {
			Sys.println(message);
		}

		Sys.println(classify("string"));
		Sys.println(classify(7));
		Sys.println(classify(true));
		Sys.println(valueFromTry(false));
		Sys.println(valueFromTry(true));
		try {
			onlyString(7);
		} catch (number:Int) {
			Sys.println("rethrown:" + number);
		}
		Sys.println(catchNativeError());
		Sys.println(catchWildcardException());
		Sys.println(catchNativeWildcardException());
		Sys.println(evaluateThrownValueOnce());
		Sys.println(rethrowNativeError());
		Sys.println(rethrowNativeWildcardException());
		Sys.println(catchTypedError());
	}

	/**
		A native Ruby error becomes the `previous` of a typed Haxe exception.
		`native` still returns the original Ruby object, and `stack` is readable
		(it is empty on Ruby; use the Ruby backtrace for frames).
	**/
	static function catchTypedError():String {
		try {
			try {
				haxe.Json.parse("{");
			} catch (error:Exception) {
				throw new FlowError("flow", 7, error);
			}
		} catch (error:FlowError) {
			var nativeCause = Std.isOfType(error.previous.native, StandardError);
			return "typed:" + error.message + ":" + error.code + ":" + nativeCause + ":" + error.stack.length + ":" + Std.string(error);
		}
		return "missing-typed-error";
	}

	static function fail():Void {
		throw "boom";
	}

	static function classify(value:Dynamic):String {
		try {
			throw value;
		} catch (message:String) {
			return "string:" + message;
		} catch (number:Int) {
			return "int:" + number;
		} catch (_:Dynamic) {
			return "dynamic";
		}
	}

	static function valueFromTry(shouldThrow:Bool):String {
		return try {
			if (shouldThrow) {
				throw "value";
			}
			"try-value";
		} catch (message:String) {
			"catch:" + message;
		}
	}

	static function onlyString(value:Dynamic):String {
		try {
			throw value;
		} catch (message:String) {
			return message;
		}
		return "unreachable";
	}

	static function catchNativeError():String {
		try {
			haxe.Json.parse("{");
		} catch (_:String) {
			return "wrong-string-catch";
		} catch (_:StandardError) {
			return "native";
		}
		return "missing-native-error";
	}

	static function catchWildcardException():String {
		try {
			throw "wildcard";
		} catch (error:haxe.Exception) {
			return error.message;
		}
	}

	static function catchNativeWildcardException():String {
		try {
			haxe.Json.parse("{");
		} catch (error:haxe.Exception) {
			return "native-wildcard:" + (error.message.length > 0);
		}
		return "missing-native-wildcard";
	}

	static function evaluateThrownValueOnce():String {
		throwEvaluations = 0;
		try {
			throw nextThrownValue();
		} catch (message:String) {
			return "once:" + message + ":" + throwEvaluations;
		}
	}

	static function nextThrownValue():String {
		throwEvaluations++;
		return "once";
	}

	static function rethrowNativeError():String {
		try {
			try {
				haxe.Json.parse("{");
			} catch (error:Dynamic) {
				throw error;
			}
		} catch (_:StandardError) {
			return "native-rethrow";
		}
		return "missing-native-rethrow";
	}

	static function rethrowNativeWildcardException():String {
		try {
			try {
				haxe.Json.parse("{");
			} catch (error:haxe.Exception) {
				throw error;
			}
		} catch (_:StandardError) {
			return "native-wildcard-rethrow";
		}
		return "missing-native-wildcard-rethrow";
	}
}
