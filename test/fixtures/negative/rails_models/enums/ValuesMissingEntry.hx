@:railsModel("values_missing_entry")
class ValuesMissingEntry extends rails.active_record.Base<ValuesMissingEntry> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn
	@:railsEnum({values: {member: 0}})
	public var role:ValuesMissingEntryRole;
}

enum abstract ValuesMissingEntryRole(String) {
	var Member = "member";
	var Admin = "admin";
}
