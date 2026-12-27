import models.User;

@:railsModel("named_foreign_key_missing")
class NamedForeignKeyMissing extends rails.active_record.Base<NamedForeignKeyMissing> {
	@:railsColumn public var userId:Int;
	@:belongsTo({foreignKey: "ownerId"}) public var user:rails.ActiveRecord.BelongsTo<User>;
}
