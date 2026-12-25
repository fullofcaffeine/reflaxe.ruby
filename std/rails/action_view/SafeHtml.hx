package rails.action_view;

/**
	HTML that Rails marked as safe (`ActiveSupport::SafeBuffer`), such as a text
	whose key ends with `_html`.

	A view prints it without escaping: `<p>${Texts.home.introHtml()}</p>`. It is
	markup, so it is not a `String`, and an attribute does not take it. No app code
	can make one, so a `String` of a user cannot become `SafeHtml`.
**/
abstract SafeHtml(String) {}
