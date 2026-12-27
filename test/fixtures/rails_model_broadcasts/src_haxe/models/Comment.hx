package models;

import rails.ActiveRecord.BelongsTo;
import rails.turbo.StreamName;

/** A comment has no board of its own, so a method finds the stream. **/
@:railsModel("comments")
class Comment extends rails.active_record.Base<Comment> {
	@:railsColumn({nullable: false})
	public var body:String;

	@:railsColumn({nullable: false})
	public var cardId:Int;

	@:belongsTo
	public var card:BelongsTo<Card>;

	@:broadcastsRefreshes
	function boardComments():Null<StreamName<Board>> {
		var board = card.board;
		return board == null ? null : StreamName.recordPart(board, "comments");
	}
}
