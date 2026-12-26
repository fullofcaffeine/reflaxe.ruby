package rails.action_controller;

import haxe.macro.Expr;
#if macro
import haxe.macro.Context;
import rails.macros.JsonValues;
import reflaxe.macros.EditorRequest;
#end

/**
	The value of `render({json: ...})`: a payload that Rails encodes as JSON.

	Rails calls `to_json` on the value, or sends a `String` unchanged as JSON
	text that is already encoded. A structure keeps its Haxe field names, so a
	Haxe client reads the text as the same typedef.

	The conversion from any type is a macro, because it needs the type of the
	value. `JsonValues` warns about a model, which sends all its columns, and
	about a value that Rails encodes to text of no use. The generated Ruby is the
	value itself.

	Interop seam (see the JSON rule in AGENTS.md): a `Dynamic` value and an
	`extern` Ruby object are not checked, because their encoding belongs to Ruby.
	The representation is `Dynamic`, because the payload has no common Haxe type.
	Nothing reads it back: there is no `to` cast and no field. The only permitted
	operation is to hand it to `render`. A method that takes any payload declares
	its parameter as `RenderJson`, and Haxe then checks each call of it.
**/
abstract RenderJson(Dynamic) {
	inline function new(value:Dynamic) {
		this = value;
	}

	@:from
	public static macro function of(payload:Expr):Expr {
		if (!EditorRequest.active()) {
			JsonValues.check(Context.typeof(payload), payload.pos);
			JsonValues.checkText(payload);
		}
		return macro @:pos(payload.pos) rails.action_controller.RenderJson.unchecked($payload);
	}

	/** Only for the expansion of `of`. **/
	@:noCompletion
	public static inline function unchecked<T>(payload:T):RenderJson {
		return new RenderJson(payload);
	}
}
