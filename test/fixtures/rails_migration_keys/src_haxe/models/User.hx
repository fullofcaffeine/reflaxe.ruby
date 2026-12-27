package models;

@:railsModel("users")
class User extends rails.active_record.Base<User> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var name:String;
}
