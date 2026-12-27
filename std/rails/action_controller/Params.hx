package rails.action_controller;

extern class Params {
	@:native("require")
	public function requireParam(key:String):Params;

	/**
		Returns Rails' own parameters object with a model scope supplied by the
		`ParamsMacro.requirePermit` expected type. Call the macro for app code; this
		generic primitive exists so the checked expansion never needs `Dynamic`.
	**/
	public function permit<TModel>(keys:Array<PermitSpec>):PermittedParams<TModel>;

	/**
		Typed facade for Rails params hash lookup.

		Haxe authors call `params.get("user_id")`; the Ruby compiler lowers it to
		`params[:user_id]` so app code avoids raw `__ruby__` while still using the
		ordinary ActionController::Parameters API.
	**/
	public function get(key:String):Null<String>;

	/**
		The value of a required segment of the current route:
		`Todo.find(params().route("id"))` emits `Todo.find(params[:id])`.

		The name must be a String literal. When the app has a `@:railsRoutes`
		class, the compiler checks it against each route that reaches the action,
		also through a `beforeAction` guard or a private method. So the value is
		never null. Use `get` for an optional segment, a query parameter, or a
		route that Rails owns.
	**/
	public function route(name:String):rails.routing.PathParam;
}
