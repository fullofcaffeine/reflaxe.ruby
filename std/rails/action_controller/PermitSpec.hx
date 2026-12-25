package rails.action_controller;

/**
	Typed strong-params permit entry.

	`ParamsMacro.requirePermit(...)` creates these specs from field refs and
	nested object literals; the compiler lowers them to Rails symbols/hashes.
**/
extern class PermitSpec {
	/** `exact` is for a key inside a JSON value, which keeps its Haxe name: `:dueOn`, not `:due_on`. **/
	public static function field(name:String, ?exact:Bool):PermitSpec;

	/** `{name: {}}`: an object with any keys. The macros write it for a JSON column in nested params. **/
	public static function object(name:String, ?exact:Bool):PermitSpec;

	public static function nested(name:String, children:Array<PermitSpec>, ?exact:Bool):PermitSpec;
}
