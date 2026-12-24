package rails.action_mailer;

/**
	Compiler-owned marker calls for ActionMailer lifecycle declarations.

	`rails.macros.MailerDsl` expands contextual Haxe calls such as
	`beforeAction(assignProductName)` and `defaults({from: "team@example.test"})`
	into these typed calls with literal arguments. The Ruby compiler recognizes
	them only inside the `static final lifecycle = { ... }` field of a
	`@:railsMailer` class and erases them into the Rails class macros
	`before_action`, `after_action`, `around_action`, `before_deliver`,
	`after_deliver`, `around_deliver`, `rescue_from`, and `default`. RailsHx adds
	no runtime mailer DSL.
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

	/** A header of a `defaults` declaration whose value Rails gets from the mailer method `method` for each message. **/
	public static function computed(name:String, method:String):LifecycleDecl;

	/** One `rescue_from`: `exception` is a Ruby constant path, and `method` is a Haxe method name. **/
	public static function rescue(exception:String, method:String):LifecycleDecl;
}
