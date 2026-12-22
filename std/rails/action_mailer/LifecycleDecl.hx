package rails.action_mailer;

/**
	Compiler-owned marker calls for ActionMailer lifecycle declarations.

	`rails.macros.MailerDsl` expands contextual Haxe calls such as
	`beforeAction(assignProductName)` and `defaults({from: "team@example.test"})`
	into these typed calls with literal arguments. The Ruby compiler recognizes
	them only inside the `static final lifecycle = { ... }` field of a
	`@:railsMailer` class and erases them into the Rails class macros
	`before_action`, `after_action`, `around_action`, and `default`. RailsHx
	adds no runtime mailer DSL.
**/
extern class LifecycleDecl {
	/**
		One action callback. `kind` is the Rails class macro, `method` and the
		`only`/`except` actions are Haxe method names.
	**/
	public static function callback(kind:String, method:String, only:Array<String>, except:Array<String>):LifecycleDecl;

	/** One `default` class macro with the headers that `header` describes. **/
	public static function defaults(headers:Array<LifecycleDecl>):LifecycleDecl;

	/**
		One header of a `defaults` declaration. `name` is the Rails header
		option, such as `reply_to`. `list` is true when the value is an array.
	**/
	public static function header(name:String, values:Array<String>, list:Bool):LifecycleDecl;
}
