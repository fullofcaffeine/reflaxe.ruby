@:railsModel("values_duplicate_stored")
class ValuesDuplicateStored extends rails.active_record.Base<ValuesDuplicateStored> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn
	@:railsEnum({values: {member: 0, admin: 0}})
	public var role:ValuesDuplicateStoredRole;
}

enum abstract ValuesDuplicateStoredRole(String) {
	var Member = "member";
	var Admin = "admin";
}
