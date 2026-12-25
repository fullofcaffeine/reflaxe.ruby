package rails.i18n;

import ruby.Symbol;

/**
	The name of a language, `:de` in Ruby. The generated class `Locales` has one
	constant for each locale of the app: `Locales.de`.

	As a String it is its name, for `<html lang=${I18n.locale}>`. For a name from a
	request, use `I18n.availableLocale`.
**/
abstract Locale(Symbol) {
	inline function new(name:Symbol) {
		this = name;
	}

	/** The locale `name`, without a check that the app has it. **/
	public static extern inline function named(name:String):Locale {
		return new Locale(Symbol.of(name));
	}

	@:to public extern inline function toString():String {
		return this.toString();
	}
}
