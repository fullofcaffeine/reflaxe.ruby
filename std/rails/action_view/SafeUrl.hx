package rails.action_view;

#if macro
import haxe.macro.Expr;
#end

/**
	URL value that Rails HHX accepts in a URL sink (`href`, `src`, `action`,
	`formaction`, `<link_to url=...>`, `<button_to url=...>`, `<form_with url=...>`).

	Rails does not check URL schemes, so a `javascript:` value in a link runs
	script when clicked. RailsHx therefore rejects arbitrary `String` expressions
	at URL sinks. Literals, Rails route helpers, and literal-prefixed paths are
	accepted directly; every other string must become a `SafeUrl` first. A
	literal prefix that a value can turn into `//host`, such as `"/" + value`,
	is not accepted directly either.

	A URL that loads page content (a stylesheet, `<base>`, a Turbo frame) must
	name its host in the source, so `checked` is not accepted there. In a frame
	or an embedded document it is a warning.

	There is no implicit conversion from `String`. Both constructors are macros
	that expand in place to one compiler-erased carrier call typed as `SafeUrl`
	(an inline function would wrap the value in a temporary block that ERB
	expressions cannot print), so no RailsHx runtime object exists in the
	generated app.
**/
abstract SafeUrl(String) to String {
	/**
		Runtime scheme allow-list. The generated Ruby keeps `value` when it is an
		`http:`, `https:`, `mailto:`, or `tel:` URL, an absolute path (`/...`), a
		fragment (`#...`), or a query (`?...`), and renders `"#"` otherwise.
		The value can still name any host.
	**/
	public static macro function checked(value:ExprOf<String>):Expr {
		return macro @:pos(value.pos) rails.action_view.TrustedValueFragments.allowListedUrl($value);
	}

	/**
		Explicit escape hatch: marks `value` as a reviewed URL without any check.
		Use it only for values that no user can influence.
	**/
	public static macro function unchecked(value:ExprOf<String>):Expr {
		return macro @:pos(value.pos) rails.action_view.TrustedValueFragments.url($value);
	}
}
