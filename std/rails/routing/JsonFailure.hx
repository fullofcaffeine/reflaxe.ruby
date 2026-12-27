package rails.routing;

#if js
/** The reason of a rejected `JsonApi` call: the server answered with a status that is no success. **/
class JsonFailure {
	public final status:Int;

	/** For the body of the answer: `failure.response.json()`. **/
	public final response:js.html.Response;

	public function new(response:js.html.Response) {
		this.status = response.status;
		this.response = response;
	}
}
#end
