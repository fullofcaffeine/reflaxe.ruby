package models;

@:railsModel("users")
class User extends rails.active_record.Base<User> {
	@:railsColumn
	public var email:String;
}
