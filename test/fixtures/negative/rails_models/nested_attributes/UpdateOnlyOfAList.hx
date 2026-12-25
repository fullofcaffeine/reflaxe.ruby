import rails.ActiveRecord.HasMany;
import rails.active_record.Base;

@:railsModel("g")
class UpdateOnlyOfAList extends Base<UpdateOnlyOfAList> {
	@:hasMany({foreignKey: "ownerId"})
	@:acceptsNestedAttributes({updateOnly: true})
	public var cards:HasMany<Card>;
}
