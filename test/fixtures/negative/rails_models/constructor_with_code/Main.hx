@:railsModel("bad_todos")
class BadTodo extends rails.active_record.Base<BadTodo> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;
	@:railsColumn public var tier = "basic";

	public function new() {
		super();
		title = "untitled";
	}
}

/** Active Record builds a loaded row without `initialize`, so RailsHx emits no model
	constructor, and code in one would never run. The error is at the first statement that is
	not the `super` call. The initial value of `tier` is not such code. **/
class Main {
	static function main() {}
}
