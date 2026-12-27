import rails.ActiveRecord.BelongsTo;
import rails.active_record.Base;

/** The place names the stream, not an argument. **/
@:railsModel("with_arguments")
class WithArgument extends Base<WithArgument> {
	@:railsColumn public var boardId:Int;

	@:belongsTo
	@:broadcastsRefreshes("board")
	public var board:BelongsTo<Board>;
}
