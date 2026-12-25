import rails.ActiveRecord.HasMany;
import rails.active_record.Base;

@:railsModel("h")
class WrongBool extends Base<WrongBool> {
	@:hasMany({foreignKey: "ownerId"})
	@:acceptsNestedAttributes({allowDestroy: "yes"})
	public var cards:HasMany<Card>;
}
