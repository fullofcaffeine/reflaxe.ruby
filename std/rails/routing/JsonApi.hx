package rails.routing;

/**
	The JSON requests that a browser sends to the server, declared once.

	```haxe
	class ProjectApi implements JsonApi {
		@:get("/projects/:id")
		static function show(id:Int):ProjectJson;

		@:post("/orders")
		static function create(order:OrderRequest):OrderReceipt;
	}
	```

	Why: `fetch("/projects/1").then(r -> r.json())` has no link to the server. A
	changed route gives a 404 in the browser, and a changed field gives `undefined`.

	How: in the client build, each function sends its request and gives a
	`Promise` of its result. In the Ruby build, the class writes no Ruby. The
	compiler compares each function with the route, the JSON that the action
	renders, and the body that the action reads (`RailsJsonApis`).

	Boundary: `rails.macros.JsonApiMacro` has the rules for the arguments. The
	types are checked when you compile. The client does not check the bytes of a
	response, so a browser with an old script can still get a new shape.
**/
@:autoBuild(rails.macros.JsonApiMacro.build())
interface JsonApi {}
