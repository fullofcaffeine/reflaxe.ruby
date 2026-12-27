package models;

@:railsModel("users")
class User extends rails.active_record.Base<User> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({index: true})
	public var name:String;

	@:railsColumn
	public var email:String;

	@:hasMany({inverseOf: "user"})
	public var todos:rails.ActiveRecord.HasMany<Todo>;
}
