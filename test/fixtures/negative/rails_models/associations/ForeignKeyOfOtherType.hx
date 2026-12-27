import models.User;

@:railsModel("foreign_key_of_other_type")
class ForeignKeyOfOtherType extends rails.active_record.Base<ForeignKeyOfOtherType> {
	@:railsColumn public var userId:String;
	@:belongsTo public var user:rails.ActiveRecord.BelongsTo<User>;
}
