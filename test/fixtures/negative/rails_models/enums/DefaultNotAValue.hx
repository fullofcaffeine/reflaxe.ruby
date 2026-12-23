@:railsModel("default_not_a_value")
class DefaultNotAValue extends rails.active_record.Base<DefaultNotAValue> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn({defaultValue: "owner"})
	@:railsEnum
	public var role:DefaultNotAValueRole;
}

enum abstract DefaultNotAValueRole(String) {
	var Member = "member";
	var Admin = "admin";
}
