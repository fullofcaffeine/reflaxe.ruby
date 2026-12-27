import models.User;

@:railsModel("bad_todos")
class BadTodo extends rails.active_record.Base<BadTodo> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;
	@:belongsTo({foreignKey: "userId", inverseOf: "todoz"})
	public var user:rails.ActiveRecord.BelongsTo<User>;
}

/** The name belongs to another model, so the compiler checks it when it emits the model. **/
class Main {
	static function main() {}
}
