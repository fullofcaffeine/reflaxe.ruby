@:railsModel("bad_todos")
class BadTodo extends rails.active_record.Base<BadTodo> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;

	static var tableName:String = "other";
}

/** The check uses the Ruby name: `tableName` is the accessor `table_name`. **/
class Main {
	static function main() {}
}
