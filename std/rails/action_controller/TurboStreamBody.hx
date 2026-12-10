package rails.action_controller;

import rails.turbo.TurboStream;

/**
	The value of `render({turboStream: ...})`: one Turbo Stream action or an
	array of them.

	turbo-rails registers a `turbo_stream` renderer that sends its argument as
	the response body with the `text/vnd.turbo-stream.html` content type. Rails
	accepts a single rendered action and an array of actions, which it writes
	in order. The two typed `@:from` casts accept exactly those shapes of
	`TurboStream` values, so an unrelated object no longer reaches the
	renderer.

	Earlier releases typed this option as `Dynamic`, and a markup `String`
	rendered as the raw, unescaped response body. To keep such code compiling
	in major 1, a `String` still converts, with a deprecation warning that
	names `TurboStream.unchecked(markup)`, the explicit form of the same raw
	render. `-D reflaxe_ruby_strict_turbo_streams` removes the conversion.

	Interop seam: the representation is `Dynamic` only because a single action
	and an array have no common Haxe type. The constructor is private, the
	casts are the only way in, and there is no way out (`to` cast or field),
	so the value cannot spread into app code. Both casts are inline identities:
	the generated Ruby is the action or the array literal, unchanged.
**/
abstract TurboStreamBody(Dynamic) {
	inline function new(value:Dynamic) {
		this = value;
	}

	@:from
	public static inline function one(stream:TurboStream):TurboStreamBody {
		return new TurboStreamBody(stream);
	}

	/**
		Several actions, written in array order. The type parameter, rather than
		`Array<TurboStream>`, keeps an `Array<Dynamic>` that collected the
		`Dynamic` results of earlier releases compiling.
	**/
	@:from
	public static inline function many<T:TurboStream>(streams:Array<T>):TurboStreamBody {
		return new TurboStreamBody(streams);
	}

	// Declared after the typed casts on purpose: Haxe tries `@:from` casts in
	// declaration order, and `TurboStream` still converts to `String` (also
	// deprecated), so a real action must match `one` first.
	#if !reflaxe_ruby_strict_turbo_streams
	@:from
	@:deprecated("render({turboStream: \"...\"}) sends hand-written markup as the response body without escaping it. Build the action with TurboStreams.*, or write TurboStream.unchecked(markup) to keep the raw render explicitly. -D reflaxe_ruby_strict_turbo_streams makes this an error.")
	static inline function implicitMarkup(markup:String):TurboStreamBody {
		return new TurboStreamBody(markup);
	}
	#end
}
