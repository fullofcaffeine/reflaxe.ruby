package rails.turbo;

import js.html.Response;
import js.lib.Promise;
import js.lib.RegExp.RegExpMatch;

// The getters and the method of the class `FetchResponse` in Turbo 8.0.23. They
// are optional, so that a test can build a detail with the part that it needs.
private typedef TurboFetchResponseFields = {
	var ?response:Response;
	var ?succeeded:Bool;
	var ?failed:Bool;
	var ?clientError:Bool;
	var ?serverError:Bool;
	var ?redirected:Bool;
	var ?location:TurboUrl;
	var ?statusCode:Int;
	var ?contentType:Null<String>;
	var ?responseText:Promise<String>;
	var ?responseHTML:Promise<Null<String>>;
	var ?isHTML:Null<RegExpMatch>;
	var ?header:(name:String) -> Null<String>;
}

/**
	The answer that Turbo gives to its events: a small wrapper around the
	`Response` of the browser.

	`responseText` and `responseHTML` read a copy of the body, so a handler can
	use them and Turbo can still render the page. `responseHTML` resolves to
	null when the answer is not HTML.

	Earlier releases gave this value the type `Dynamic`. Code that needs that
	type still compiles, with a deprecation warning;
	`-D reflaxe_ruby_strict_types` removes these conversions.
**/
@:forward(response, succeeded, failed, clientError, serverError, redirected, location, statusCode, contentType, responseText, responseHTML, header)
abstract TurboFetchResponse(TurboFetchResponseFields) from TurboFetchResponseFields {
	/** Turbo gives the match of a pattern here, or a value that is not an array. **/
	public var isHTML(get, never):Bool;

	inline function get_isHTML():Bool {
		return Std.isOfType(this.isHTML, Array);
	}

	#if !reflaxe_ruby_strict_types
	@:to
	@:deprecated("TurboFetchResponse is typed: read its fields, and do not convert it to another type. -D reflaxe_ruby_strict_types makes this an error.")
	function toUnchecked<T>():T {
		return (this : Dynamic);
	}

	@:op(a.b)
	@:deprecated("TurboFetchResponse has no field with this name. -D reflaxe_ruby_strict_types makes this an error.")
	function readUnchecked(name:String):Dynamic {
		var value:Dynamic = Reflect.field(this, name);
		// A method of the browser object fails when it loses its object.
		return Reflect.isFunction(value) ? value.bind(this) : value;
	}
	#end
}
