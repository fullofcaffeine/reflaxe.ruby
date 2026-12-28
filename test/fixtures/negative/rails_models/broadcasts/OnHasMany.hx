import rails.ActiveRecord.HasMany;
import rails.active_record.Base;

/** A list of records is not one stream. **/
@:railsModel("on_has_manies")
class OnHasMany extends Base<OnHasMany> {
	@:railsColumn public var title:String;

	@:hasMany({foreignKey: "boardId"})
	@:broadcastsRefreshes
	public var cards:HasMany<Card>;
}
