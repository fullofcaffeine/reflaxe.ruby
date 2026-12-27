import rails.ActiveRecord.HasMany;
import rails.active_record.Base;
import rails.active_record.NestedValues;

@:railsModel("k")
class RejectWrongSignature extends Base<RejectWrongSignature> {
	@:hasMany({foreignKey: "ownerId"})
	@:acceptsNestedAttributes({rejectIf: withoutOwner})
	public var cards:HasMany<Card>;

	function withoutOwner(values:NestedValues<Card>):String {
		return "";
	}
}
