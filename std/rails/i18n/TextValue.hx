package rails.i18n;

/**
	A value for `%{name}` in a plain text: a `String`, an `Int`, or a `Float`.

	Rails calls `to_s` on it. Format a date first, with `I18n.l`. Markup is no
	`TextValue`, because a view escapes a plain text: use a key that ends with
	`_html`.

	The carrier is `Dynamic` because Ruby gets the value itself, of any of these
	types. There is no conversion out of the abstract, so the `Dynamic` does not
	reach app code.
**/
abstract TextValue(Dynamic) from String from Int from Float {}
