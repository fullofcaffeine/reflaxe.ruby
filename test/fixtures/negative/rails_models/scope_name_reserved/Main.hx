@:railsModel("bad_todos")
class BadTodo extends rails.active_record.Base<BadTodo> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;

	@:railsScope("new")
	public static function fresh() {
		return BadTodo.where({title: "fresh"});
	}
}

/** Active Record raises ArgumentError at class load for a scope with a restricted name.
	The name of the Haxe method is free, but the scope name is `new`. **/
class Main {
	static function main() {}
}
