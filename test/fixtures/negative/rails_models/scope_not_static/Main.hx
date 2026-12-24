@:railsModel("bad_todos")
class BadTodo extends rails.active_record.Base<BadTodo> {
	@:railsColumn public var title:String;

	@:railsScope public function badScope() {
		return BadTodo.where({title: "bad"});
	}
}

class Main {
	static function main() {}
}
