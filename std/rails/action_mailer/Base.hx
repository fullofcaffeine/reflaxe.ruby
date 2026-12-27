package rails.action_mailer;

@:autoBuild(rails.macros.MailerMacro.build())
class Base {
	public function new() {}

	/*
		Typed access to Rails parameterized mailer params.

		Haxe code passes a `MailParam<T>` token, so the compiler can type-check
		the returned value and lower the call to Rails' native `params[:key]`
		instead of pretending the params hash is a normal object.
	 */
	public function param<T>(key:MailParam<T>):T {
		return cast null;
	}

	@:rubyKwargs
	public function render(options:MailRenderOptions):Void {}

	@:rubyKwargs
	@:rubyBlockArg
	public function mail(options:MailOptions, ?block:MailFormat->Void):MessageDelivery {
		return cast null;
	}

	@:native("attachments")
	public function attachments():Attachments {
		return cast null;
	}

	/**
		The Ruby name of the mail action that is running, such as
		`welcome_from_params`: Rails' `action_name`. Lifecycle callbacks read it
		to tell the actions apart, because Rails passes them no arguments.
	**/
	@:native("action_name")
	public function actionName():String {
		return cast null;
	}

	/**
		The message of the action, Rails' `message`. A delivery callback reads its
		headers and body here. Only a message that `mail(...)` has built has them.
	**/
	@:native("message")
	public function message():MailMessage {
		return cast null;
	}
}
