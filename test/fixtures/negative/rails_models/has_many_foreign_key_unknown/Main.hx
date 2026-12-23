import models.Todo;

@:railsModel("bad_todos")
class BadTodo extends rails.active_record.Base<BadTodo> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;
	@:hasMany({foreignKey: "ownerId"})
	public var todos:rails.ActiveRecord.HasMany<Todo>;
}

/** The name belongs to another model, so the compiler checks it when it emits the model. **/
class Main {
	static function main() {}
}
