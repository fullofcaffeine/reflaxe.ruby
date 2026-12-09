package reflaxe.ruby.rails;

import reflaxe.ruby.ast.RubyAST.RubyExpr;

/**
	Owns the Ruby form of `rails.active_job.DeserializationError.raise(...)`.

	Rails defines `ActiveJob::DeserializationError#initialize` with no
	parameter. It reads its message and backtrace from `$!`, the exception Ruby
	is rescuing at that moment, so the error can only be raised inside a
	`rescue` (Rails itself does `rescue` / `raise DeserializationError` in
	`ActiveJob::Arguments.deserialize`). `DeserializationError.new(message)` is
	an `ArgumentError`, and `discard_on` never sees the error.

	So the two forms of the facade lower to:

	- `raise()`: `raise ActiveJob::DeserializationError`. The Haxe call is in a
	  `catch`, which is a Ruby `rescue`, and Rails wraps the caught exception.
	- `raise(message)`: a `begin` / `rescue` that first raises `message` as the
	  cause, then raises the Rails error from the `rescue`.

	The compiler root supplies the compiled message; this module returns
	ordinary RubyAST and prints nothing.
**/
class RailsActiveJobErrorLowering {
	static inline final DESERIALIZATION_ERROR = "ActiveJob::DeserializationError";

	/** True for the static `raise` of the typed extern, by Haxe path or by its `@:native` Ruby name. **/
	public static function isDeserializationRaise(owner:String, name:String):Bool {
		return name == "raise" && (owner == "rails.active_job.DeserializationError" || owner == DESERIALIZATION_ERROR);
	}

	/** `message` is null for the form without an argument. **/
	public static function raiseDeserializationError(message:Null<RubyExpr>):RubyExpr {
		var raiseRailsError = RubyRaise(RubyConstantPath(DESERIALIZATION_ERROR));
		if (message == null) {
			return raiseRailsError;
		}
		return RubyBeginRescue([RubyExprStatement(RubyRaise(message))], [
			{
				exceptionClasses: ["StandardError"],
				binding: null,
				body: [RubyExprStatement(raiseRailsError)]
			}
		]);
	}
}
