import rails.ActiveRecord.BelongsTo;
import rails.active_record.Base;

@:railsModel("b")
class OnAPolymorphic extends Base<OnAPolymorphic> {
	@:railsColumn
	public var holderId:Int;

	@:railsColumn
	public var holderType:String;

	@:belongsTo({polymorphic: true})
	@:acceptsNestedAttributes
	public var holder:BelongsTo<Holder>;
}
