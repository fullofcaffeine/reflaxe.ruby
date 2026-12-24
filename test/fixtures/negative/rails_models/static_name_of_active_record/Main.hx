@:railsModel("bad_todos")
class BadTodo extends rails.active_record.Base<BadTodo> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;

	public static var limit:Int = 10;
}

/** A static variable becomes a class-level accessor, so its Ruby name must not be a class method of ActiveRecord::Base. **/
class Main {
	static function main() {}
}
