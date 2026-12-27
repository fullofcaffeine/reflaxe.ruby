import rails.action_controller.Status;
import rails.macros.ControllerDsl.*;
import rails.macros.RoutesDsl.*;
import rails.routing.JsonApi;

typedef CardJson = {id:Int, title:String};
typedef CardList = {cards:Array<CardJson>, total:Int};
typedef CardRequest = {title:String, ?note:String};
typedef Renamed = {id:Int, name:String};

@:railsController
class CardsController extends rails.action_controller.Base {
	public function index():Void {
		render({json: {cards: [{id: 1, title: "Ada"}], total: 1}});
	}

	public function show():Void {
		if (params().get("id") == "0") {
			// The answer of an error has a type of its own.
			render({json: {error: "none"}, status: Status.notFound});
			return;
		}
		var card:CardJson = {id: 1, title: "Ada"};
		render({json: card});
	}

	public function create():Void {
		var card = jsonBody(CardRequest);
		render({json: {id: 1, title: card.title}, status: Status.created});
	}

	public function archived():Void {
		render({json: "[]"});
	}

	public function destroy():Void {
		head(Status.noContent);
	}
}

@:railsRoutes
class AppRoutes {
	static final routes = {
		get("board/cards", to(CardsController, index));
		get("cards/:card_id", to(CardsController, show));
		constraints({subdomain: "old"}, {
			get("cards/:id/history", to(CardsController, archived));
		});
		get("cards/:id/history", to(CardsController, show));
		post("cards", to(CardsController, create));
		delete("cards/:card_id", to(CardsController, destroy));
	};
}

/** No error. **/
class CardApi implements JsonApi {
	@:get("/board/cards.json")
	static function index(?page:Int):CardList;

	@:get("/cards/:id")
	static function show(id:Int):CardJson;

	@:post("/cards")
	static function create(card:CardRequest):CardJson;

	// Two actions can answer this, so nothing is compared.

	@:get("/cards/:id/history")
	static function history(id:Int):CardJson;

	@:delete("/cards/:id")
	static function destroy(id:Int):Void;
}

class WrongApi implements JsonApi {
	@:get("/cards")
	static function noRouteForTheMethod():CardList;

	@:get("/card/:id")
	static function noRoute(id:Int):CardJson;

	@:get("/cards/:id")
	static function otherResult(id:Int):Renamed;

	@:get("/board/cards")
	static function listOfAnotherType():Array<CardJson>;

	@:post("/cards")
	static function otherBody(card:{name:String}):CardJson;

	@:get("/cards/:id")
	static function noJson(id:Int):Map<String, Int>;
}

class Main {
	static function main() {}
}
