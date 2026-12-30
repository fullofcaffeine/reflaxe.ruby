package shared;

import rails.action_controller.JsonPage;
import rails.routing.JsonApi;
import shared.OrderRequest;
import shared.ProjectJson;

typedef OrderReceipt = {order:OrderRequest, count:Int};

// The requests of the browser. The server build compares them with the routes and
// the controllers, and the client build sends them.
class ProjectApi implements JsonApi {
	@:get("/projects.json")
	static function index(?page:Int, ?search:String):ProjectPageJson;

	@:get("/browse")
	static function browse(?page:Int):JsonPage<ProjectJson>;

	@:get("/projects/:id")
	static function show(id:Int):ProjectJson;

	@:post("/orders")
	static function order(order:OrderRequest):OrderReceipt;

	@:post("/orders/many")
	static function many(lines:Array<OrderLine>):{skus:Array<String>};

	@:post("/orders/rename")
	static function rename(name:String):{name:String};

	@:delete("/projects/:id")
	static function remove(id:String):Void;
}
