@:railsModel("literal_mapping_on_abstract")
class LiteralMappingOnAbstract extends rails.active_record.Base<LiteralMappingOnAbstract> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn
	@:railsEnum({member: "member", admin: "admin"})
	public var role:LiteralMappingOnAbstractRole;
}

enum abstract LiteralMappingOnAbstractRole(String) {
	var Member = "member";
	var Admin = "admin";
}
