package models;

import rails.ActiveRecord.BelongsTo;

@:railsModel("steps")
class Step extends rails.active_record.Base<Step> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn
	public var cardId:Null<Int>;

	@:railsColumn
	public var title:Null<String>;

	@:railsColumn
	public var doneBy:Null<String>;

	@:belongsTo({optional: true})
	public var card:BelongsTo<Card>;
}
