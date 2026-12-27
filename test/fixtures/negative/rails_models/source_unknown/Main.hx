import models.Todo;
import models.User;

@:railsModel("bad_todos")
class BadTodo extends rails.active_record.Base<BadTodo> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;
	@:hasMany public var todos:rails.ActiveRecord.HasMany<Todo>;
	@:hasMany({through: "todos", source: "usr"})
	public var owners:rails.ActiveRecord.HasMany<User>;
}

/** The name belongs to another model, so the compiler checks it when it emits the model. **/
class Main {
	static function main() {}
}
