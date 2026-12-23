package rails.turbo;

import haxe.extern.EitherType;
import js.html.AbortSignal;
import js.html.ReferrerPolicy;
import js.html.RequestCache;
import js.html.RequestCredentials;
import js.html.RequestMode;
import js.html.RequestRedirect;

private typedef TurboFetchOptionFields = {
	// Turbo 8.0.23 sets these seven (class `FetchRequest`).
	var ?method:String;
	var ?headers:TurboRequestHeaders;
	var ?body:TurboRequestBody;
	var ?credentials:EitherType<RequestCredentials, String>;
	var ?redirect:EitherType<RequestRedirect, String>;
	var ?signal:AbortSignal;
	var ?referrer:String;
	// The browser also reads these when a handler adds them.
	var ?cache:EitherType<RequestCache, String>;
	var ?integrity:String;
	var ?keepalive:Bool;
	var ?mode:EitherType<RequestMode, String>;
	var ?priority:String;
	var ?referrerPolicy:EitherType<ReferrerPolicy, String>;
}

/**
	The `fetchOptions` of `turbo:before-fetch-request`: the options that Turbo
	gives to the browser function `fetch`. A handler may change them before the
	request starts. To add one header, use `Turbo.addFetchRequestHeader`.

	Earlier releases gave them the type `Dynamic`. Code that needs that type
	still compiles, with a deprecation warning; `-D reflaxe_ruby_strict_types`
	removes these conversions.
**/
@:forward
abstract TurboFetchOptions(TurboFetchOptionFields) from TurboFetchOptionFields to TurboFetchOptionFields {
	#if !reflaxe_ruby_strict_types
	@:to
	@:deprecated("TurboFetchOptions is typed: read its fields, and do not convert it to another type. -D reflaxe_ruby_strict_types makes this an error.")
	function toUnchecked<T>():T {
		return (this : Dynamic);
	}

	@:op(a.b)
	@:deprecated("TurboFetchOptions has no field with this name. -D reflaxe_ruby_strict_types makes this an error.")
	function readUnchecked(name:String):Dynamic {
		return Reflect.field(this, name);
	}

	@:op(a.b)
	@:deprecated("TurboFetchOptions has no field with this name. -D reflaxe_ruby_strict_types makes this an error.")
	function writeUnchecked(name:String, value:Dynamic):Dynamic {
		Reflect.setField(this, name, value);
		return value;
	}
	#end
}
