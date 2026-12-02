package rails.action_view;

#if macro
import haxe.macro.Expr;
#end

/**
	Explicit trust marker for script text in Rails HHX.

	Rails prints `javascript_tag` content and inline `on*` handlers as script.
	HTML escaping is the wrong escaping context there, so RailsHx accepts only
	compile-time string literals at those sinks. `TrustedScript` is the audited
	escape hatch for script text that the compiler cannot see as a literal.

	There is no implicit conversion from `String`: the only constructor is the
	loudly named `unchecked`, which the compiler erases to the plain Ruby value.
	See `docs/railshx-escape-hatch-security-audit.md`.
**/
abstract TrustedScript(String) to String {
	/**
		Marks `value` as reviewed script text. Nothing is checked or escaped: the
		caller is responsible for making sure no untrusted data reaches `value`.

		This is a macro so the call expands in place to one compiler-erased
		carrier call typed as `TrustedScript`. An inline function would wrap the
		value in a temporary block that ERB expressions cannot print.
	**/
	public static macro function unchecked(value:ExprOf<String>):Expr {
		return macro @:pos(value.pos) rails.action_view.TrustedValueFragments.script($value);
	}
}
