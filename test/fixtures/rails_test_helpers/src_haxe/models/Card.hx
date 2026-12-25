package models;

import rails.ActiveRecord.BelongsTo;

@:railsModel("cards")
class Card extends rails.active_record.Base<Card> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn
	public var boardId:Null<Int>;

	@:railsColumn
	public var title:Null<String>;

	// The migration takes the column type `string` from the enum.
	@:railsColumn({defaultValue: "open"})
	public var state:CardState;

	@:railsColumn
	public var assignedTo:Null<String>;

	@:belongsTo({optional: true})
	public var board:BelongsTo<Board>;
}

@:railsEnum
enum abstract CardState(String) {
	var Open = "open";
	var Done = "done";
}
