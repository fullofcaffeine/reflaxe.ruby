import rails.active_record.Base;

@:railsModel("a")
class OnAColumn extends Base<OnAColumn> {
	@:railsColumn
	@:acceptsNestedAttributes
	public var title:String;
}
