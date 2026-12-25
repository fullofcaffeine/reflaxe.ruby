import rails.ActiveRecord.HasMany;
import rails.active_record.Base;

@:railsModel("c")
class UnknownOption extends Base<UnknownOption> {
	@:hasMany({foreignKey: "ownerId"})
	@:acceptsNestedAttributes({allowDestory: true})
	public var cards:HasMany<Card>;
}
