import rails.ActiveRecord.HasMany;
import rails.active_record.Base;

@:railsModel("i")
class NotAnObject extends Base<NotAnObject> {
	@:hasMany({foreignKey: "ownerId"})
	@:acceptsNestedAttributes("cards")
	public var cards:HasMany<Card>;
}
