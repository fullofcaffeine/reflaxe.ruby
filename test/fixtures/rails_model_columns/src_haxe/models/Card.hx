package models;

import rails.ActiveRecord.BelongsTo;

@:railsModel("cards")
class Card extends rails.active_record.Base<Card> {
	@:railsColumn
	public var boardId:Null<Int>;

	@:belongsTo({optional: true})
	public var board:BelongsTo<Board>;

	@:railsColumn({dbType: "json"})
	public var data:Null<{}>;

	@:railsColumn
	public var day:Null<ruby.Date>;
}
