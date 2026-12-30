package controllers;

import rails.action_controller.BadRequest;
import rails.action_controller.Status;
import rails.macros.ControllerDsl.*;
import shared.OrderRequest;

typedef LineList = Array<OrderLine>;

private enum abstract Priority(Int) {
	var Low = 1;
	var High = 2;
}

private typedef Priorities = haxe.DynamicAccess<Priority>;

@:railsController
class OrdersController extends ApplicationController {
	static final lifecycle = {
		rescueFrom(BadRequest, wrongBody);
	}

	public function create():Void {
		var order = jsonBody(OrderRequest);
		var count = 0;
		for (line in order.lines) {
			count += line.count;
		}
		render({json: {order: order, count: count}, status: Status.created});
	}

	public function many():Void {
		var lines = jsonBody(LineList);
		render({json: {skus: [for (line in lines) line.sku]}});
	}

	public function priorities():Void {
		var bySku = jsonBody(Priorities);
		render({json: {high: [for (sku => priority in bySku) if (priority == High) sku]}});
	}

	public function rename():Void {
		renamed(jsonBody(String));
	}

	// The JsonApi check follows this call from the action.
	function renamed(name:String):Void {
		render({json: {name: name}});
	}

	function wrongBody(error:BadRequest):Void {
		render({json: {error: error.message()}, status: Status.badRequest});
	}
}
