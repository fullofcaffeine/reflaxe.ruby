package rails.action_controller;

/**
	The value of `render({locals: ...})`: the locals hash of a template render.

	Typed renders do not build this value by hand. `ViewMacro.renderTemplate`
	(and its `WithLayout`/`WithLayoutStatus` forms) take a `Template<TLocals>`,
	check the locals object against `TLocals` (`RHX2009`), and pass the result
	here. A `render({template: "path", locals: {...}})` written by hand has no
	template type to check against, so Rails reports a missing or misspelled
	local only when the template renders.

	Earlier releases typed this field as `Dynamic`. To keep such code compiling
	in major 1, an object still converts implicitly, with a deprecation warning
	that names the typed path; `-D reflaxe_ruby_strict_render_locals` removes
	the implicit conversion, so the code becomes a compile error. Code that
	means to skip the check says so with `RenderLocals.unchecked({...})`.

	Interop seam: the representation is `Dynamic` because a locals object has
	no common Haxe type. The `{}` constraint rejects scalars such as `Int` or
	`Bool`, which Rails would reject at render time; there is no way back out of
	the abstract, so the value cannot spread into app code. Every conversion is
	an inline identity: the compiler still sees the object literal and emits
	the usual snake_case Rails locals hash.
**/
abstract RenderLocals(Dynamic) {
	inline function new(locals:Dynamic) {
		this = locals;
	}

	/**
		Locals that no `Template<TLocals>` checks. Rails raises when the
		template reads a local that the object does not provide. Prefer
		`ViewMacro.renderTemplate(this, Template.of(View), {...})`.
	**/
	public static inline function unchecked<T:{}>(locals:T):RenderLocals {
		return new RenderLocals(locals);
	}

	#if !reflaxe_ruby_strict_render_locals
	@:from
	@:deprecated("render({locals: ...}) does not check the locals against a template. Use ViewMacro.renderTemplate(this, Template.of(View), {...}), or write RenderLocals.unchecked({...}) to keep the unchecked render. -D reflaxe_ruby_strict_render_locals makes this an error.")
	static inline function implicitUnchecked<T:{}>(locals:T):RenderLocals {
		return new RenderLocals(locals);
	}
	#end
}
