package models;

@:railsModel("replies")
class Reply extends rails.active_record.Base<Reply> {
	@:railsColumn public var entryId:Int;
	@:belongsTo public var entry:rails.ActiveRecord.BelongsTo<Entri>;
}
