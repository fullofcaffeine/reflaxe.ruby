package ruby;

/**
	Typed extern for Ruby's `StandardError`.

	RailsHx lifecycle DSLs read `@:native` exception constants from extern
	classes, which gives Haxe completion/type checking while preserving the
	ordinary Ruby constant in generated code. The Rails exceptions of `rails.*`
	extend it, so a handler for several of them can take a `StandardError`.
**/
@:native("StandardError")
extern class StandardError {
	/** The text of the exception. **/
	public function message():String;
}
