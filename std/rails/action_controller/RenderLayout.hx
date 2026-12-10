package rails.action_controller;

import haxe.extern.EitherType;
import rails.action_view.Layout;

/**
	The value of `render({layout: ...})`.

	Rails' `render layout:` takes a layout name, `true` (the controller's
	default layout), or `false` (no layout); any other value raises
	`ArgumentError` when the action renders. The `@:from` casts accept exactly
	those shapes, so the mistake moves to the Haxe compile.

	Prefer `Template.layout(LayoutView)` or `Layout.named("path")`, which check
	the layout path. A plain string stays accepted because earlier releases took
	any value here and `ViewMacro` passes the checked path as a string literal.
	Every cast is an inline identity, so the generated Ruby is unchanged.
**/
abstract RenderLayout(EitherType<String, Bool>) {
	inline function new(value:EitherType<String, Bool>) {
		this = value;
	}

	/** A typed layout reference from `Template.layout(...)` or `Layout.named(...)`. **/
	@:from
	public static inline function of(layout:Layout):RenderLayout {
		return new RenderLayout((layout : String));
	}

	/** A Rails layout name, such as `"admin"` for `app/views/layouts/admin`. **/
	@:from
	public static inline function named(name:String):RenderLayout {
		return new RenderLayout(name);
	}

	/** `true` renders with the controller's default layout; `false` renders without one. **/
	@:from
	public static inline function enabled(useLayout:Bool):RenderLayout {
		return new RenderLayout(useLayout);
	}

	/** Renders without a layout: Rails' `layout: false`. **/
	public static inline function none():RenderLayout {
		return new RenderLayout(false);
	}
}
