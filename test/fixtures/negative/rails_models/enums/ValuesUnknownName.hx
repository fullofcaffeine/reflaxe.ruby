@:railsModel("values_unknown_name")
class ValuesUnknownName extends rails.active_record.Base<ValuesUnknownName> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn
	@:railsEnum({values: {member: 0, admin: 1, owner: 2}})
	public var role:ValuesUnknownNameRole;
}

enum abstract ValuesUnknownNameRole(String) {
	var Member = "member";
	var Admin = "admin";
}
