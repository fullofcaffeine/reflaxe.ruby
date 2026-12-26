import haxe.DynamicAccess;
import rails.action_controller.PermittedParams;
import rails.action_controller.RenderJson;
import rails.active_support.TimeWithZone;

enum abstract Size(String) {
	var Small = "small";
}

// A structure can contain itself.
typedef Tree = {
	var label:String;
	var ?children:Array<Tree>;
}

// Rails calls `as_json` of the object.
class Money {
	final cents:Int;

	public function new(cents:Int) {
		this.cents = cents;
	}

	public function asJson(?options:DynamicAccess<String>):String {
		return cents + " cents";
	}
}

@:railsModel("users")
class User extends rails.active_record.Base<User> {
	@:railsColumn
	public var name:String;

	public function serializableHash(?options:DynamicAccess<String>):{name:String} {
		return {name: name};
	}
}

// Each value is correct, also with the strict define.

@:railsController
class ReportsController extends rails.action_controller.Base {
	public function index():Void {
		var tree:Tree = {label: "root", children: [{label: "leaf"}]};
		var at:Null<TimeWithZone> = null;
		var permitted:PermittedParams<User> = null;
		render({json: tree});
		render({
			json: {
				size: Size.Small,
				count: 1,
				rate: 0.5,
				open: true,
				note: (null : Null<String>)
			}
		});
		render({json: ([] : Array<{rows:Array<DynamicAccess<Int>>}>)});
		render({json: {at: at, on: ruby.Date.today()}});
		render({json: haxe.Json.stringify({a: 1})});
		render({json: '{"a": [1]}'});
		render({json: '{"a": ${tree.children.length}}'});
		render({json: tree.label});
		render({json: null});
		render({json: []});
		render({json: permitted});
		render({json: new Money(5)});
		render({json: User.first()});
		var body:RenderJson = {a: 1};
		render({json: body});
	}
}

class Main {
	static function main() {
		trace(ReportsController);
	}
}
