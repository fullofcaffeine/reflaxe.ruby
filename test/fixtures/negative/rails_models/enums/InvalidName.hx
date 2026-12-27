@:railsModel("invalid_name")
class InvalidName extends rails.active_record.Base<InvalidName> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn
	@:railsEnum
	public var role:InvalidNameRole;
}

enum abstract InvalidNameRole(String) {
	var Member = "member";
	var InReview = "In-Review";
}
