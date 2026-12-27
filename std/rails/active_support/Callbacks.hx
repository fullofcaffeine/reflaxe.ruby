package rails.active_support;

import ruby.Symbol;

/** `Kernel.throw`, only for the one signal of Rails callbacks. **/
@:native("Kernel")
private extern class KernelSignal {
	@:native("throw")
	public static function send(signal:Symbol):Void;
}

/** The signal that a Rails callback gives to stop the work that follows it. **/
class Callbacks {
	/**
		Stops the callback chain: Rails' `throw :abort`.

		Call it in a before callback. In `beforeDeliver` of a mailer, Rails then
		does not send the message. In a `beforeSave` of a model, Rails does not save
		the record. No code after the call runs. Outside a callback, Ruby raises
		`UncaughtThrowError`.
	**/
	public static extern inline function abort():Void {
		KernelSignal.send(Symbol.of("abort"));
	}
}
