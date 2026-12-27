package models;

import rails.ActiveRecord;

@:railsModel("todos")
class EarlyTodo extends ActiveRecord {
	@:railsColumn({type: "integer", primaryKey: true})
	public var id:Int;

	@:railsColumn({type: "string", nullable: false})
	public var title:String;

	@:railsColumn({type: "integer", nullable: false})
	public var userId:Int;

	@:belongsTo public var user:rails.ActiveRecord.BelongsTo<LateUser>;
}
