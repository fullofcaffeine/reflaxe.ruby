package rails.routing;

#if js
import haxe.Json;
import js.Browser;
import js.html.Headers;
import js.html.RequestInit;
import js.lib.Promise;

/**
	What a function of a `JsonApi` does in the browser. The macro writes the calls.

	Rails refuses a request that changes data without the token of the page
	(`csrf_meta_tags`), so each request that is no GET has it. The browser sends the
	cookies only to the own server, and so the paths have no host.
**/
@:noCompletion
class JsonRequest {
	public static function send<Result, Body>(method:String, path:String, ?body:Body):Promise<Result> {
		var headers = new Headers();
		headers.set("Accept", "application/json");
		var init:RequestInit = {method: method, headers: headers};
		if (body != null) {
			headers.set("Content-Type", "application/json");
			init.body = Json.stringify(body);
		}
		if (method != "GET") {
			var token = Browser.document.querySelector("meta[name=csrf-token]")?.getAttribute("content");
			if (token != null) {
				headers.set("X-CSRF-Token", token);
			}
		}
		return Browser.window.fetch(path, init).then(response -> {
			if (!response.ok) {
				return Promise.reject(new JsonFailure(response));
			}
			// `head(Status.noContent)` sends no text. `Json.parse` gives `Dynamic`, and the
			// Ruby build has checked that the action renders `Result`.
			return response.text().then(text -> text == "" ? null : Json.parse(text));
		});
	}

	/** One value in a path. A `/` in it does not start a new segment. **/
	public static function segment<T>(value:T):String {
		return StringTools.urlEncode(Std.string(value));
	}

	/** The query of a path. A null value is left out. **/
	public static function query(values:haxe.DynamicAccess<Null<String>>):String {
		var parts = [
			for (name => value in values)
				if (value != null) name + "=" + StringTools.urlEncode(value)
		];
		return parts.length == 0 ? "" : "?" + parts.join("&");
	}

	/** The text of a query value, or null. **/
	public static function text<T>(value:Null<T>):Null<String> {
		return value == null ? null : Std.string(value);
	}
}
#end
