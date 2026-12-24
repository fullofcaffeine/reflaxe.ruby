import rails.ActiveRecord.HasMany;
import rails.active_record.Base;

@:railsModel("d")
class WrongRejectIf extends Base<WrongRejectIf> {
	@:hasMany({foreignKey: "ownerId"})
	@:acceptsNestedAttributes({rejectIf: "titleBlank"})
	public var cards:HasMany<Card>;
}
