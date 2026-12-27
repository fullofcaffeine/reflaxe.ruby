package rails.test;

import rails.action_controller.FlashKey;

/**
	The flash messages of the last request of a test, as `Request.flash`.

	It has the names that `FlashStore` has in a controller, but it only reads. A
	message that the last request did not have is `null`. After `followRedirect()`,
	the message of the first request is still there, as on the page.
**/
extern class RequestFlash {
	/** `flash[:notice]` **/
	public function notice():Null<String>;

	/** `flash[:alert]` **/
	public function alert():Null<String>;

	/** `flash[:warning]` for a declared `FlashKey`. **/
	public function get(key:FlashKey):Null<String>;
}
