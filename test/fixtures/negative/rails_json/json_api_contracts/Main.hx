import rails.action_controller.RenderJson;
import rails.action_controller.Status;
import rails.macros.ControllerDsl.*;
import rails.macros.RoutesDsl.*;
import rails.routing.JsonApi;

typedef Line = {sku:String};
typedef Lines = Array<Line>;
typedef Receipt = {count:Int};

@:railsController
class OrdersController extends rails.action_controller.Base {
	public function many():Void {
		var lines = jsonBody(Lines);
		if (lines.length == 0) {
			send({error: "empty"}, Status.badRequest);
			return;
		}
		accepted(lines.length);
	}

	function accepted(count:Int):Void {
		var receipt:Receipt = {count: count};
		send(receipt, Status.created);
	}

	function send(value:RenderJson, status:Status):Void {
		render({json: value, status: status});
	}

	public function rename():Void {
		var name = jsonBody(String);
		if (name == "") {
			rejected({error: "blank"}, Status.ok);
			return;
		}
		// Two paths reach the same render. Diagnose its mismatch just once.
		if (name == "current") {
			showName(name);
		} else {
			retry(name, 1);
		}
	}

	function retry(name:String, left:Int):Void {
		if (left > 0) {
			retry(name, left - 1);
		} else {
			showName(name);
		}
	}

	function rejected(value:RenderJson, status:Status):Void {
		status = Status.badRequest;
		render({json: value, status: status});
	}

	function showName(name:String):Void {
		// An unrelated render on another receiver is not the response.
		new Preview().render({json: {preview: name}});
		render({json: {name: name}});
	}
}

private class Preview {
	public function new() {}

	public function render(options:{json:{preview:String}}):Void {}
}

@:railsRoutes
class AppRoutes {
	static final routes = {
		post("orders", to(OrdersController, many));
		post("rename", to(OrdersController, rename));
	};
}

class OrderApi implements JsonApi {
	@:post("/orders")
	static function order(lines:Lines):Receipt;

	@:post("/rename")
	static function rename(name:String):{name:String};
}

class WrongApi implements JsonApi {
	@:post("/orders")
	static function wrongLines(lines:Array<Int>):Receipt;

	@:post("/rename")
	static function wrongName(name:Int):{name:String};

	@:post("/orders")
	static function wrongReceipt(lines:Lines):{total:Int};

	@:post("/rename")
	static function wrongResult(name:String):Receipt;
}

class Main {
	static function main() {}
}
