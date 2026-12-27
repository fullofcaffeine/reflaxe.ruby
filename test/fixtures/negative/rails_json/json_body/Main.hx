import rails.macros.ControllerDsl.jsonBody;

typedef WithDate = {name:String, ?day:Date};
typedef WithMap = {inner:{counts:Map<String, Int>}};
typedef Tree = {name:String, children:Array<Tree>};
typedef Gaps = {values:Array<Null<Int>>};
typedef Open = {data:Dynamic};
typedef Good = {name:String};

@:railsController
class OrdersController extends rails.action_controller.Base {
	public function date():Void {
		jsonBody(WithDate);
	}

	public function map():Void {
		jsonBody(WithMap);
	}

	public function tree():Void {
		jsonBody(Tree);
	}

	public function gaps():Void {
		jsonBody(Gaps);
	}

	public function open():Void {
		jsonBody(Open);
	}

	public function noType():Void {
		jsonBody({name: ""});
	}

	public function unknownType():Void {
		jsonBody(Missing);
	}

	public function wrongField():Void {
		jsonBody(Good).nam;
	}

	public function wrongUse():Void {
		var count:Int = jsonBody(Good).name;
	}
}

class Main {
	static function main() {}
}
