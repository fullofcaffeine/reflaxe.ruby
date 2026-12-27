@:railsModel("not_an_enum_abstract")
class NotAnEnumAbstract extends rails.active_record.Base<NotAnEnumAbstract> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn
	@:railsEnum
	public var role:Bool;
}
