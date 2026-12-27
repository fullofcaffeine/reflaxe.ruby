package rails.turbo;

import js.html.Blob;
import js.html.File;
import js.html.FormData;
import js.html.URLSearchParams;

// The methods that `FormData` and `URLSearchParams` both have.
private extern class TurboRequestFields {
	@:overload(function(name:String, value:File):Void {})
	@:overload(function(name:String, value:Blob, ?filename:String):Void {})
	function append(name:String, value:String):Void;
	@:overload(function(name:String, value:File):Void {})
	@:overload(function(name:String, value:Blob, ?filename:String):Void {})
	function set(name:String, value:String):Void;
	function delete(name:String):Void;
	function has(name:String):Bool;
}

/**
	The `body` of the Turbo fetch options. Turbo puts a `FormData` or a
	`URLSearchParams` here, or null for a `GET` request. The fields that both
	have can be used directly. A handler may also write a text or a `Blob`.
**/
@:forward
abstract TurboRequestBody(TurboRequestFields) {
	@:from
	static inline function fromFormData(value:FormData):TurboRequestBody {
		return fromBody(value);
	}

	@:from
	static inline function fromSearchParams(value:URLSearchParams):TurboRequestBody {
		return fromBody(value);
	}

	@:from
	static inline function fromText(value:String):TurboRequestBody {
		return fromBody(value);
	}

	@:from
	static inline function fromBlob(value:Blob):TurboRequestBody {
		return fromBody(value);
	}

	/** The body as `FormData`, or null when it is another kind. **/
	public inline function formData():Null<FormData> {
		return Std.downcast((this : {}), FormData);
	}

	/** The body as `URLSearchParams`, or null when it is another kind. **/
	public inline function searchParams():Null<URLSearchParams> {
		return Std.downcast((this : {}), URLSearchParams);
	}

	// The browser accepts all four kinds, and Haxe has no common type for them.
	static inline function fromBody<T>(value:T):TurboRequestBody {
		return cast value;
	}

	#if !reflaxe_ruby_strict_types
	@:to
	@:deprecated("TurboRequestBody is typed: use its fields, formData() or searchParams(). -D reflaxe_ruby_strict_types makes this an error.")
	function toUnchecked<T>():T {
		return (this : Dynamic);
	}

	@:op(a.b)
	@:deprecated("TurboRequestBody has no field with this name. Use formData() or searchParams(). -D reflaxe_ruby_strict_types makes this an error.")
	function readUnchecked(name:String):Dynamic {
		var value:Dynamic = Reflect.field(this, name);
		// A method of the browser object fails when it loses its object.
		return Reflect.isFunction(value) ? value.bind(this) : value;
	}
	#end
}
