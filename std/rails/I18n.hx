package rails;

import rails.i18n.Locale;
import rails.i18n.LocalizeFormat;
import rails.i18n.TextGroup;

/**
	The Rails `I18n` module: the current locale, dates in the language of the
	user, and a text whose key is not known at compile time.

	A text with a known key comes from the class that
	`bin/rails generate hxruby:translations` writes:
	`Texts.todos.index.title()`. See `docs/railshx-translations-guide.md`.
**/
@:native("I18n")
extern class I18n {
	/** The locale of this request or thread. Rails does not reset it, so use `withLocale` around a request. **/
	public static var locale:Locale;

	@:native("default_locale")
	public static var defaultLocale(default, never):Locale;

	/** Each locale that has a text, also from a gem. **/
	@:native("available_locales")
	public static var availableLocales(default, never):Array<Locale>;

	/** Runs `block` with `locale`, and then sets the locale back, also after an exception. **/
	@:native("with_locale")
	@:rubyBlockArg
	public static function withLocale<T>(locale:Locale, block:() -> T):T;

	/**
		The available locale with this name, or null. Use it for a name from a
		request: `I18n.locale = ` raises `I18n::InvalidLocale` for a wrong one.
	**/
	public static function availableLocale(name:Null<String>):Null<Locale>;

	/**
		A date or a time in the current language: `l(due_on, format: :short)`.

		Without `format`, Rails uses `default`. `LocalizeFormat` has the formats of
		Rails, and `Texts.date.formats` has those of the app. A null value raises
		`I18n::ArgumentError`, as in Rails.
	**/
	@:overload(function(value:ruby.Date, ?format:LocalizeFormat):String {})
	@:overload(function(value:ruby.Time, ?format:LocalizeFormat):String {})
	@:overload(function(value:rails.active_support.TimeWithZone, ?format:LocalizeFormat):String {})
	public static function l(value:Date, ?format:LocalizeFormat):String;

	/**
		The text of `group` whose key is `key`, or `fallback` when there is none:
		`I18n.t(todo.status, scope: "todos.statuses", default: "Unknown")`.

		For a key that comes from data. A `switch` over an enum with one text for
		each case is better, because Haxe then finds a missing text. The result is
		plain text, so a view escapes it.
	**/
	public static function lookup(group:TextGroup, key:String, fallback:String):String;
}
