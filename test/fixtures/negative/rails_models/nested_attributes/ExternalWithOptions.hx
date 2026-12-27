import rails.ActiveRecord.HasMany;
import rails.active_record.Base;

@:railsModel("m")
class ExternalWithOptions extends Base<ExternalWithOptions> {
	@:hasMany({foreignKey: "ownerId"})
	@:acceptsNestedAttributes({external: true, limit: 3})
	public var cards:HasMany<Card>;
}
