import models.User;

@:railsModel("foreign_key_missing")
class ForeignKeyMissing extends rails.active_record.Base<ForeignKeyMissing> {
	@:belongsTo public var user:rails.ActiveRecord.BelongsTo<User>;
}
