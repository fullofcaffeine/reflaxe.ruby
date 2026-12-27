package rails.test;

import rails.action_controller.SessionKey;

/**
	The session after the last request of a test, as `Request.session()`.

	It takes the `SessionKey` that the controller uses, so the value has the
	declared type. It only reads, because Rails ignores a write between two requests
	of an integration test: make the request that sets the value.
**/
extern class RequestSession {
	/** `session[:name]`, or `null` when the session has no value for the key. **/
	public function get<T>(key:SessionKey<T>):Null<T>;
}
