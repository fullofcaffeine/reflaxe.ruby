@:railsModel("default_of_other_type")
class DefaultOfOtherType extends rails.active_record.Base<DefaultOfOtherType> {
	@:railsColumn({defaultValue: "not_bool"})
	public var enabled:Bool;
}
