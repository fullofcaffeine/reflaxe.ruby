import models.User;

@:railsModel("through_on_belongs_to")
class ThroughOnBelongsTo extends rails.active_record.Base<ThroughOnBelongsTo> {
	@:railsColumn public var userId:Int;
	@:belongsTo({through: "todos"}) public var user:rails.ActiveRecord.BelongsTo<User>;
}
