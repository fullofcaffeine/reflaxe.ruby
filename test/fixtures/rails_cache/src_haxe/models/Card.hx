package models;

@:railsModel("cards")
@:railsTimestamps
class Card extends rails.active_record.Base<Card> {
	@:railsColumn
	public var name:String;

	@:railsColumn
	public var boardId:Int;

	// A changed card changes `updated_at` of its board, and so the key of the board.
	@:belongsTo({touch: true, inverseOf: "cards"})
	public var board:rails.ActiveRecord.BelongsTo<Board>;
}
