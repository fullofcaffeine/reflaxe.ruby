@:railsModel("bad_todos")
class BadTodo extends rails.active_record.Base<BadTodo> {
	@:railsColumn public var title:String;

	@:railsDefaultScope public static function badDefaultScope(title:String) {
		return BadTodo.where({title: title});
	}
}

class Main {
	static function main() {}
}
