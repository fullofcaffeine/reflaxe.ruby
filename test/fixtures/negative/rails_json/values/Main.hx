import haxe.Int64;
import haxe.io.Bytes;
import rails.action_controller.RenderJson;

@:railsModel("users")
class User extends rails.active_record.Base<User> {
	@:railsColumn
	public var name:String;

	@:railsColumn
	public var email:String;

	@:railsColumn
	public var passwordDigest:String;

	@:hasMany
	public var notes:rails.ActiveRecord.HasMany<Note>;
}

@:railsModel("notes")
class Note extends rails.active_record.Base<Note> {
	@:railsColumn
	public var userId:Int;

	@:belongsTo
	public var user:rails.ActiveRecord.BelongsTo<User>;
}

class Point {
	public var xPos:Int = 1;

	public function new() {}
}

enum Trend {
	Steady;
	Growing(by:Int);
}

typedef Report = {
	var trend:Trend;
}

@:railsController
class ReportsController extends rails.action_controller.Base {
	public function records():Void {
		render({json: User.first()});
		render({json: User.all()});
		render({json: User.first().notes});
		render({json: {users: User.all().toArray()}});
		// The parameter type `RenderJson` checks the value of each call.
		respond(User.first());
		respondTo(format -> format.json(() -> render({json: {owner: {user: User.first()}}})));
	}

	public function values():Void {
		var report:Report = {trend: Growing(2)};
		render({json: report});
		render({json: ["a" => 1]});
		render({json: {at: Date.now()}});
		render({json: [new Point()]});
		render({json: {read: () -> 1}});
		render({json: Bytes.ofString("a")});
		render({json: ([] : Array<Int64>)});
		render({json: "saved"});
		render({json: "{a: 1}"});
		// Without the strict define, nothing says that these are wrong.
		var any:Dynamic = {name: "Ada"};
		render({json: any});
		open(1);
	}

	function respond(body:RenderJson):Void {
		render({json: body});
	}

	function open<T>(value:T):Void {
		render({json: value});
	}
}

class Main {
	static function main() {
		trace(ReportsController);
	}
}
