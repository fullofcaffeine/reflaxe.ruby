import models.User;

@:railsModel("misspelled_foreign_key")
class MisspelledForeignKey extends rails.active_record.Base<MisspelledForeignKey> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;
	@:belongsTo({foreignKey: "usrId"})
	public var user:rails.ActiveRecord.BelongsTo<User>;
}
