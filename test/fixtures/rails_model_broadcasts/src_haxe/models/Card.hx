package models;

import rails.ActiveRecord.BelongsTo;
import rails.ActiveRecord.HasMany;

/** A page of the board shows each change of a card. **/
@:railsModel("cards")
class Card extends rails.active_record.Base<Card> {
	@:railsColumn({nullable: false})
	public var title:String;

	@:railsColumn({nullable: true})
	public var boardId:Null<Int>;

	@:belongsTo({optional: true})
	@:broadcastsRefreshes
	public var board:BelongsTo<Board>;

	@:hasMany({inverseOf: "card"})
	public var comments:HasMany<Comment>;
}
