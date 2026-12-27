package rails.active_record;

/**
	Typed extern for `ActiveRecord::StaleObjectError`.

	Rails raises it when a model has a `lockVersion:Int` column and another
	request saved the row first. Catch it to show the current row again:

	```haxe
	try {
		invoice.update({region: "eu"});
	} catch (conflict:StaleObjectError) {
		// Nothing was saved.
	}
	```
**/
@:native("ActiveRecord::StaleObjectError")
extern class StaleObjectError extends ruby.StandardError {
	/** The Rails name of the refused write: `update` or `destroy`. **/
	@:native("attempted_action")
	public function attemptedAction():String;
}
