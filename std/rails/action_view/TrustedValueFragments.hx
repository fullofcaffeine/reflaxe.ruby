package rails.action_view;

/**
	Compiler-erased Ruby carriers behind `SafeUrl` and `TrustedScript`.

	App code must use those abstracts, not this class. The generic
	`@:rubyExtensionExpr` contract substitutes the typed value into the literal
	template below, so the trust markers cost nothing at runtime and the runtime
	URL check is one ordinary Ruby expression instead of a RailsHx helper module.
	`@:rubyAllowRaw` is required by that contract; the templates are fixed here
	and never come from app code.
**/
@:rubyNoEmit
@:rubyAllowRaw
extern class TrustedValueFragments {
	@:rubyExtensionExpr({schema: 1, template: "{0}"})
	public static function script(value:String):TrustedScript;

	@:rubyExtensionExpr({schema: 1, template: "{0}"})
	public static function url(value:String):SafeUrl;

	// The allow-list is anchored at the start of the string, so leading
	// whitespace or control characters (which browsers strip before reading the
	// scheme) fall through to the inert "#" value.
	@:rubyExtensionExpr({schema: 1, template: "({0}).to_s.then { |url| url.match?(/\\A(?:https?:|mailto:|tel:|\\/|#|\\?)/i) ? url : \"#\" }"})
	public static function allowListedUrl(value:String):SafeUrl;
}
