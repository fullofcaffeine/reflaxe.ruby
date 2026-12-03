package rails.action_view;

/**
	Compiler-erased Ruby carriers behind `SafeUrl`, `TrustedScript`, `SafeCss`,
	and `SafeSrcset`.

	App code must use those abstracts, not this class. The generic
	`@:rubyExtensionExpr` contract substitutes the typed value into the literal
	template below, so the trust markers cost nothing at runtime and each runtime
	check is one ordinary Ruby expression instead of a RailsHx helper module.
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

	@:rubyExtensionExpr({schema: 1, template: "{0}"})
	public static function css(value:String):SafeCss;

	// One value of `SafeCss.declarations`. The allow-list has no `(`, `:`, `;`,
	// `\`, or quote, so a value cannot call `url(...)`, end its declaration, or
	// start a CSS escape. Generic so that numbers print through `to_s`.
	@:rubyExtensionExpr({schema: 1, template: "({0}).to_s.then { |css| css.match?(/\\A[\\w .,%+\\-#]*\\z/) ? css : \"\" }"})
	public static function cssValue<T>(value:T):String;

	@:rubyExtensionExpr({schema: 1, template: "{0}"})
	public static function srcset(value:String):SafeSrcset;

	// One URL of `SafeSrcset.candidates`. Whitespace and commas separate srcset
	// candidates, so they are percent-encoded inside a URL.
	@:rubyExtensionExpr({schema: 1, template: "({0}).to_s.gsub(/[\\s,]/) { |char| \"%\" + char.ord.to_s(16).upcase.rjust(2, \"0\") }"})
	public static function srcsetUrl(value:SafeUrl):String;
}
