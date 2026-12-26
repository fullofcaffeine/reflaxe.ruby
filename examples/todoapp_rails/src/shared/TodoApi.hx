package shared;

import rails.routing.JsonApi;

// The JSON requests of the browser.
//
// Try it: write "/todo.json". Haxe stops the Ruby build with "no route of the app
// answers GET /todo.json". With `fetch`, a user finds this mistake.
class TodoApi implements JsonApi {
	@:get("/todos.json")
	static function open():Array<TodoJson>;
}
