@:railsModel("enum_field_of_other_type")
class EnumFieldOfOtherType extends rails.active_record.Base<EnumFieldOfOtherType> {
	@:railsColumn
	@:railsEnum({open: "open"})
	public var status:Int;
}
