// Compiler fixture: exception-flow regression cases.
//
// These cases were part of `examples/exception_flow` until the example became
// a language-tour entry. They pin catch order over a `Dynamic` thrown value,
// `try` as a value, rethrow of an unmatched value, native Ruby errors caught
// as `ruby.StandardError` or `haxe.Exception`, single evaluation of the thrown
// expression, and rethrow of a native error.
// The program depends on Ruby behavior (`haxe.Json.parse` raises a native Ruby
// error), so the Haxe interpreter is not an oracle for it.
// `Dynamic` is used on purpose: the cases test how a value of unknown type
// reaches each typed catch. It is not a model for application code.
// Owner: `scripts/ci/exception-flow-smoke.js` (stdout, generated shapes, and
// the uncaught-error backtrace) and the `exception_flow_regressions` snapshot.
import ruby.StandardError;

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
