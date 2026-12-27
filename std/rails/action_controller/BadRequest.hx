package rails.action_controller;

/**
	Typed extern for Rails' `ActionController::BadRequest`. Rails answers it with
	the status 400.

	`jsonBody` of `ControllerDsl` throws it for a request with another shape. Use
	`rescueFrom(BadRequest, handler)` to send `error.message()` to the client.
**/
@:native("ActionController::BadRequest")
extern class BadRequest extends ruby.StandardError {
	public function new(?message:String);
}
