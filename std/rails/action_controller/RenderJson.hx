package rails.action_controller;

/**
	The value of `render({json: ...})`: a payload that Rails encodes as JSON.

	Rails calls `to_json` on the value, or sends a `String` unchanged as JSON
	text that is already encoded. The payload is deliberately open: a model,
	`PermittedParams`, an array, or a typed structure all render, and the
	encoding belongs to Rails (`as_json`/`to_json` and the serializers of the
	app), not to RailsHx.

	Interop seam (see the JSON rule in AGENTS.md): RailsHx cannot prove that an
	arbitrary Ruby object encodes to the JSON a client expects, so this type
	does not model the document. What it does limit is the direction of flow.
	The `@:from` cast accepts a value of any static type without widening it to
	`Dynamic` at the call site, and there is no way back out (no `to` cast, no
	field), so the payload cannot be read as `Dynamic` in app code. The only
	permitted operation is to hand it to `render`. Give the payload a typedef
	when a client depends on its shape; a schema-derived JSON contract would
	replace this seam. The representation is `Dynamic` because the payload has
	no common Haxe type; the cast is an inline identity and the generated Ruby
	is unchanged.
**/
abstract RenderJson(Dynamic) {
	inline function new(value:Dynamic) {
		this = value;
	}

	@:from
	public static inline function of<T>(payload:T):RenderJson {
		return new RenderJson(payload);
	}
}
