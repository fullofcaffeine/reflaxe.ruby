import rails.ActiveRecord.HasMany;
import rails.active_record.Base;
import rails.active_record.NestedValues;

@:railsModel("j")
class RejectUnknown extends Base<RejectUnknown> {
	@:hasMany({foreignKey: "ownerId"})
	@:acceptsNestedAttributes({rejectIf: withoutOwnr})
	public var cards:HasMany<Card>;

	function withoutOwner(values:NestedValues<Card>):Bool {
		return values.isBlank(Card.f.ownerId);
	}
}
