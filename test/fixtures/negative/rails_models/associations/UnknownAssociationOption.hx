import models.User;

@:railsModel("unknown_association_option")
class UnknownAssociationOption extends rails.active_record.Base<UnknownAssociationOption> {
	@:railsColumn public var userId:Int;
	@:belongsTo({magic: true}) public var user:rails.ActiveRecord.BelongsTo<User>;
}
