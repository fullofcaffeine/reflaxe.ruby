import rails.ActiveRecord.HasOne;
import rails.active_record.Base;

@:railsModel("f")
class LimitOfOneRecord extends Base<LimitOfOneRecord> {
	@:hasOne({foreignKey: "ownerId"})
	@:acceptsNestedAttributes({limit: 1})
	public var card:HasOne<Card>;
}
