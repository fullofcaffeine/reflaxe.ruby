package rails.test;

import rails.action_controller.CookieKey;

/**
	The cookies that the browser of a test has after its last request, as
	`Request.cookies()`.

	It takes the `CookieKey` that the controller uses. The value is the text that
	the browser has. A cookie that a controller deleted reads as an empty text,
	and one that no response sent is `null`. A signed or an encrypted cookie reads
	as its encoded text.
**/
extern class RequestCookies {
	/** `cookies[:name]`, or `null` when no response sent the cookie. **/
	public function get(key:CookieKey):Null<String>;
}
