import rails.routing.JsonApi;

class CardApi implements JsonApi {
	@:get("/cards/:id")
	static function show(id:Int):{title:String};
}

class Main {
	static function main() {
		// Only a browser sends the request.
		CardApi.show(1);
	}
}
