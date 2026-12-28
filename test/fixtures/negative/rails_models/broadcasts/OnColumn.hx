import rails.active_record.Base;

/** A column is no stream. **/
@:railsModel("on_columns")
class OnColumn extends Base<OnColumn> {
	@:railsColumn
	@:broadcastsRefreshes
	public var title:String;
}
