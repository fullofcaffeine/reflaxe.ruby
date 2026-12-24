@:railsModel("target_not_a_model")
class TargetNotAModel extends rails.active_record.Base<TargetNotAModel> {
	@:railsColumn public var ownerId:Int;
	@:belongsTo public var owner:rails.ActiveRecord.BelongsTo<TargetNotAModelPlainOwner>;
}

class TargetNotAModelPlainOwner {}
