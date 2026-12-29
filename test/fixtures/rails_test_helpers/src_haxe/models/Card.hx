package models;

import rails.ActiveRecord.BelongsTo;
import rails.ActiveRecord.HasMany;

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

	@:native("priority_label")
	@:railsColumn
	public var label:Null<String>;

	@:belongsTo({optional: true})
	public var board:BelongsTo<Board>;

	@:hasMany
	@:acceptsNestedAttributes({allowDestroy: true, rejectIf: "allBlank"})
	public var steps:HasMany<Step>;
}

@:railsEnum
enum abstract CardState(String) {
	var Open = "open";
	var Done = "done";
}
