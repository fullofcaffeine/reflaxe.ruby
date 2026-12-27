package rails.i18n;

import ruby.Symbol;

/**
	A format of `I18n.l`: a key below `date.formats` for a date, and below
	`time.formats` for a time.

	The names here are the formats that Rails itself has for both. The generated
	class has the formats of the app: `Texts.date.formats.long`.
**/
abstract LocalizeFormat(Symbol) {
	/** `Jan 02` or `02 Jan 03:00`. **/
	public static var Short(get, never):LocalizeFormat;

	/** `January 02, 2026` or `January 02, 2026 03:00`. **/
	public static var Long(get, never):LocalizeFormat;

	inline function new(name:Symbol) {
		this = name;
	}

	/** The format `name`, without a check that the locale files have it. **/
	public static extern inline function named(name:String):LocalizeFormat {
		return new LocalizeFormat(Symbol.of(name));
	}

	static extern inline function get_Short():LocalizeFormat {
		return named("short");
	}

	static extern inline function get_Long():LocalizeFormat {
		return named("long");
	}
}
