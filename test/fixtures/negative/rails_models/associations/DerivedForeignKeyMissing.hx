import models.User;

@:railsModel("derived_foreign_key_missing")
class DerivedForeignKeyMissing extends rails.active_record.Base<DerivedForeignKeyMissing> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;
	@:belongsTo
	public var owner:rails.ActiveRecord.BelongsTo<User>;
}
