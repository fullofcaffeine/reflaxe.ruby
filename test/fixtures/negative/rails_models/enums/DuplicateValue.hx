@:railsModel("duplicate_value")
class DuplicateValue extends rails.active_record.Base<DuplicateValue> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn
	@:railsEnum
	public var role:DuplicateValueRole;
}

enum abstract DuplicateValueRole(String) {
	var Member = "member";
	var Admin = "admin";
	var Root = "admin";
}
