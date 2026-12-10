package rails.turbo;

/**
	One rendered Turbo Stream action: the `<turbo-stream>` markup that
	`TurboStreams.append/prepend/before/after/replace/update/remove/refresh`
	builds in a controller.

	At runtime the value is the `ActiveSupport::SafeBuffer` that the turbo-rails
	`turbo_stream` tag builder returns; the compiler lowers each call to that
	builder, so no Haxe code ever constructs this value. The abstract is opaque
	on purpose:

	- there is no `from String`, so markup in a plain string cannot pass for a
	  server-rendered stream action;
	- the action is not text in app code. Earlier releases returned `Dynamic`,
	  and the Rails value is a `String` subclass, so `var s:String = action`
	  worked. That conversion stays in major 1 with a deprecation warning;
	  `-D reflaxe_ruby_strict_turbo_streams` removes it.

	Its consumer is `render({turboStream: ...})`, which takes one action or an
	array of them (`rails.action_controller.TurboStreamBody`).

	`unchecked(markup)` is the explicit escape for hand-written stream markup,
	which earlier releases accepted silently through a `Dynamic` render option.
	Rails sends that string as the response body without escaping it, so the
	call is a raw HTML sink (see docs/railshx-escape-hatch-security-audit.md).
	Prefer a typed action with a server-rendered partial.
**/
abstract TurboStream(String) {
	inline function new(markup:String) {
		this = markup;
	}

	/**
		Wraps hand-written `<turbo-stream>` markup. Rails renders it unescaped:
		pass only markup the application builds from trusted parts.
	**/
	public static inline function unchecked(markup:String):TurboStream {
		return new TurboStream(markup);
	}

	#if !reflaxe_ruby_strict_turbo_streams
	@:to
	@:deprecated("A TurboStream action is not a String: pass it to render({turboStream: ...}). It converts only for compatibility, because turbo-rails returns an ActiveSupport::SafeBuffer. -D reflaxe_ruby_strict_turbo_streams makes this an error.")
	inline function implicitMarkup():String {
		return this;
	}
	#end
}
