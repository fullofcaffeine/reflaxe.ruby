package models.process;

@:railsModel("steps")
class Step extends rails.active_record.Base<Step> {
	@:railsColumn public var processId:Int;
	@:belongsTo public var process:rails.ActiveRecord.BelongsTo<models.Process>;
}
