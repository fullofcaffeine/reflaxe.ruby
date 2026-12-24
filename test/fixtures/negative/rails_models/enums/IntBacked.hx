@:railsModel("int_backed")
class IntBacked extends rails.active_record.Base<IntBacked> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn
	@:railsEnum
	public var role:IntBackedRole;
}

enum abstract IntBackedRole(Int) {
	var Member = 0;
	var Admin = 1;
}
