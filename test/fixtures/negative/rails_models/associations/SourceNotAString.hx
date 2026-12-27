import models.Todo;
import models.User;

@:railsModel("source_not_a_string")
class SourceNotAString extends rails.active_record.Base<SourceNotAString> {
	@:hasMany public var todos:rails.ActiveRecord.HasMany<Todo>;
	@:hasMany({through: "todos", source: true}) public var todoOwners:rails.ActiveRecord.HasMany<User>;
}
