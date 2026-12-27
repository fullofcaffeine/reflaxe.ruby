package rails.test;

import haxe.macro.Expr;

/**
	The options of one test request.

	- `params`: the form or JSON values. `params(Todo, {title: "Ship"})` checks
	  them against a model. A plain object such as `{page: "2"}` is sent as it is
	  written, so its names are the ones that the controller reads.
	- `headers`: the request headers.
	- `as`: the encoder of the body, such as `"json"`.
**/
typedef RequestOptions<TParams, THeaders> = {
	@:optional var params:TParams;
	@:optional var headers:THeaders;
	@:optional var as:String;
}

/**
	Typed request helpers for Haxe-authored Rails integration tests.

	These functions are compiler-erased facades. In `@:railsTest` sources they
	lower to ordinary ActionDispatch helpers such as `get(path)` and
	`post(path, params: {...})`, plus response inspection calls such as
	`response.body`; if they reach runtime, the compiler missed a required
	RailsHx lowering step.
**/
class Request {
	/**
		The params of a model form: `post(Routes.todosPath(), {params: params(Todo, {title: "Ship"})})`
		sends `{"todo" => {title: "Ship"}}`.

		Each name is a column or an external attribute of the model. Each value has
		the type of its column, or is a `String`, because a form sends text. A Rails
		test drops a misspelled param without an error.

		The nested attributes of an association are `cardsAttributes: [{title: "One"}]`,
		with the columns of the model of that association, and `_destroy: true`.
	**/
	public static macro function params(model:Expr, ?attributes:Expr):Expr {
		return RequestParams.modelParams(model, attributes);
	}

	public static function get<TParams, THeaders>(path:String, ?options:RequestOptions<TParams, THeaders>):Void {
		unlowered("get");
	}

	public static function post<TParams, THeaders>(path:String, ?options:RequestOptions<TParams, THeaders>):Void {
		unlowered("post");
	}

	public static function patch<TParams, THeaders>(path:String, ?options:RequestOptions<TParams, THeaders>):Void {
		unlowered("patch");
	}

	public static function put<TParams, THeaders>(path:String, ?options:RequestOptions<TParams, THeaders>):Void {
		unlowered("put");
	}

	public static function head<TParams, THeaders>(path:String, ?options:RequestOptions<TParams, THeaders>):Void {
		unlowered("head");
	}

	public static function delete<TParams, THeaders>(path:String, ?options:RequestOptions<TParams, THeaders>):Void {
		unlowered("delete");
	}

	/** Requests the page of the last redirect: Rails' `follow_redirect!`. Rails raises when the last response is no redirect. **/
	public static function followRedirect():Void {
		unlowered("followRedirect");
	}

	public static function responseBody():String {
		unlowered("responseBody");
		return "";
	}

	public static function responseMediaType():Null<String> {
		unlowered("responseMediaType");
		return null;
	}

	/**
		The flash messages of the last request: `equal("Saved", flash.notice())`.
		It is available after the first request of the test.
	**/
	public static var flash(get, never):RequestFlash;

	static function get_flash():RequestFlash {
		throw "rails.test.Request.flash must be lowered by reflaxe.ruby.";
	}

	/** The session after the last request: `equal(todo.id, session().get(TodoSession.lastViewedTodoId))`. **/
	public static function session():RequestSession {
		throw "rails.test.Request.session must be lowered by reflaxe.ruby.";
	}

	/** The cookies after the last request: `equal("open", cookies().get(TodoCookies.filter))`. **/
	public static function cookies():RequestCookies {
		throw "rails.test.Request.cookies must be lowered by reflaxe.ruby.";
	}

	static function unlowered(name:String):Void {
		throw 'rails.test.Request.$name must be lowered by reflaxe.ruby.';
	}
}
