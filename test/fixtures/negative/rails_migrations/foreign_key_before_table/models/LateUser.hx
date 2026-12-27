package models;

import rails.ActiveRecord;

@:railsModel("users")
class LateUser extends ActiveRecord {
	@:railsColumn({type: "integer", primaryKey: true})
	public var id:Int;

	@:railsColumn({type: "string", nullable: false})
	public var name:String;
}
