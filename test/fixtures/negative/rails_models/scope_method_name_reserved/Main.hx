@:railsModel("bad_todos")
class BadTodo extends rails.active_record.Base<BadTodo> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;

	@:railsScope
	public static function superclass() {
		return BadTodo.where({title: "fresh"});
	}
}

class Main {
	static function main() {}
}
