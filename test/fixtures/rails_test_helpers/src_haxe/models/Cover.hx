package models;

import rails.ActiveRecord.BelongsTo;

@:railsModel("covers")
class Cover extends rails.active_record.Base<Cover> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn
	public var boardId:Null<Int>;

	@:railsColumn
	public var color:Null<String>;

	@:belongsTo({optional: true})
	public var board:BelongsTo<Board>;
}
