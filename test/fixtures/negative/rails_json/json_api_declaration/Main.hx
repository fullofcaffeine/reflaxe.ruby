import rails.routing.JsonApi;

class Wrong implements JsonApi {
	@:get("/cards/:id")
	static function noArgument(card:Int):Int;

	@:post("/cards")
	static function twoBodies(title:String, note:String):Int;

	@:get("https://example.com/cards")
	static function otherHost():Int;

	@:get("/cards?page=1")
	static function withQuery():Int;

	static function noMethod():Int;

	@:get("/cards")
	static function withCode():Int {
		return 1;
	}

	@:get("/cards")
	static function noResult();

	@:get("/cards")
	function notStatic():Int;
}

class Main {
	static function main() {}
}
