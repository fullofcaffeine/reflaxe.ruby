import models.Todo;

@:railsModel("unknown_dependent")
class UnknownDependent extends rails.active_record.Base<UnknownDependent> {
	@:hasMany({dependent: "explode"}) public var todos:rails.ActiveRecord.HasMany<Todo>;
}
