@:railsModel("enum_value_not_a_literal")
class EnumValueNotALiteral extends rails.active_record.Base<EnumValueNotALiteral> {
	@:railsColumn
	@:railsEnum({open: true})
	public var status:String;
}
