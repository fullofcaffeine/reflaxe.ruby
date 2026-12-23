import models.Todo;
import models.User;

@:railsModel("misspelled_through")
class MisspelledThrough extends rails.active_record.Base<MisspelledThrough> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;
	@:hasMany public var todos:rails.ActiveRecord.HasMany<Todo>;
	@:hasMany({through: "todoz", source: "user"})
	public var owners:rails.ActiveRecord.HasMany<User>;
}
