package rails.i18n;

import rails.action_view.SafeHtml;

/**
	A value for `%{name}` in a text whose key ends with `_html`.

	Rails escapes it, except when it is `SafeHtml`, such as another `_html` text.
	The carrier is `Dynamic` for the reason that `TextValue` gives.
**/
abstract HtmlValue(Dynamic) from String from Int from Float from SafeHtml {}
