import rails.ActiveRecord.HasMany;
import rails.active_record.Base;

@:railsModel("n")
class ExternalFalse extends Base<ExternalFalse> {
	@:hasMany({foreignKey: "ownerId"})
	@:acceptsNestedAttributes({external: false})
	public var cards:HasMany<Card>;
}
