@:railsModel("enum_option_shape")
class EnumOptionShape extends rails.active_record.Base<EnumOptionShape> {
	@:railsColumn
	@:railsEnum("open")
	public var status:String;
}
