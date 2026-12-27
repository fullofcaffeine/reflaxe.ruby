package rails.turbo;

import haxe.DynamicAccess;

/**
	The headers of a Turbo request: a plain JavaScript object with one text for
	each header name, not a `Headers` object.

	Read and write a header as `headers["X-Token"]`, or as `headers.Accept` when
	the name is a valid Haxe field name.
**/
@:forward
abstract TurboRequestHeaders(DynamicAccess<String>) from DynamicAccess<String> from Dynamic<String> to DynamicAccess<String> {
	@:arrayAccess
	@:op(a.b)
	inline function read(name:String):Null<String> {
		return this[name];
	}

	@:arrayAccess
	@:op(a.b)
	inline function write(name:String, value:TurboHeaderValue):String {
		return this[name] = value;
	}
}

/** A header is text. A number or a `Bool` becomes the text that `fetch` would send. **/
private abstract TurboHeaderValue(String) from String to String {
	@:from
	static inline function fromFloat(value:Float):TurboHeaderValue {
		return Std.string(value);
	}

	@:from
	static inline function fromBool(value:Bool):TurboHeaderValue {
		return Std.string(value);
	}
}
