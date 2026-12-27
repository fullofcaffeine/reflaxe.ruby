import rails.ActiveRecord.HasMany;
import rails.active_record.Base;

@:railsModel("e")
class WrongLimit extends Base<WrongLimit> {
	@:hasMany({foreignKey: "ownerId"})
	@:acceptsNestedAttributes({limit: 0})
	public var cards:HasMany<Card>;
}
