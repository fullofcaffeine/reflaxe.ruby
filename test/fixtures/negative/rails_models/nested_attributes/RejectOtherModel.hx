import rails.ActiveRecord.HasMany;
import rails.active_record.Base;
import rails.active_record.NestedValues;

@:railsModel("l")
class RejectOtherModel extends Base<RejectOtherModel> {
	@:hasMany({foreignKey: "ownerId"})
	@:acceptsNestedAttributes({rejectIf: withoutOwner})
	public var cards:HasMany<Card>;

	function withoutOwner(values:NestedValues<RejectOtherModel>):Bool {
		return true;
	}
}
