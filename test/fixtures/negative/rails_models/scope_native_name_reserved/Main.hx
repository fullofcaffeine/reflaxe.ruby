@:railsModel("bad_todos")
class BadTodo extends rails.active_record.Base<BadTodo> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;

	@:native("new") @:railsScope
	public static function fresh() {
		return BadTodo.where({title: "fresh"});
	}
}

class Main {
	static function main() {}
}
