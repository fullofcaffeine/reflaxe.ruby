package rails.turbo;

import js.Browser;
import js.html.URL;

/**
	An address that Turbo gives as a `URL` object: the request of
	`turbo:before-fetch-request` and the location of a `TurboFetchResponse`.
	(`turbo:visit` and `turbo:before-visit` give a text.)

	Earlier releases typed the request address as `String`. The conversions keep
	that use, and now with the correct value: text comes from `href`, and a text
	that is written to the detail becomes a `URL`, which Turbo needs.
**/
@:forward
abstract TurboUrl(URL) from URL to URL {
	@:from
	static function parse(address:String):TurboUrl {
		return new URL(address, Browser.document.baseURI);
	}

	@:to
	public function toString():String {
		return this == null ? null : this.href;
	}
}
