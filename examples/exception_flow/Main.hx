// Language tour: typed exceptions.
//
// Demonstrates: an application error class with its own typed field, thrown
// and caught through Haxe `throw`/`try`/`catch`.
// Mistake prevented: a misspelled field on a rescued error.
// In plain Ruby (general knowledge): `error.kode` raises `NoMethodError`
// inside the rescue block, when that error path runs.
// Try it: in `catchTypedError`, change `error.code` to `error.kode`
// -> FlowError has no field kode (Suggestion: code)
// Type safety: `catch (error:FlowError)` gives the block a `FlowError`, so
// `error.code` is an `Int` and `error.previous` is the typed cause. The outer
// catch does not run for any other error type.
// IntelliSense: editors should complete `code` on the caught `FlowError`, next
// to the inherited `message`, `previous`, `native`, and `stack`.
// Ruby output: structural `raise`/`begin`/`rescue`. A class that extends
// `haxe.Exception` is an ordinary Ruby error class: `FlowError` emits
// `class FlowError < HxException`, `raise FlowError.new(...)`, and
// `rescue FlowError => error`.
// The regression cases for catch order, native Ruby errors and rethrow are in
// `test/fixtures/exception_flow_regressions`; `npm run test:exception-flow`
// runs both programs.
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
	static function main():Void {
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
}
