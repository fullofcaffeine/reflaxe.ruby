import rails.active_record.Base;

/** RailsHx writes no Ruby for a Rails-owned model. **/
@:railsModel("owned_on_classes")
@:broadcastsRefreshes
extern class OwnedOnClass extends Base<OwnedOnClass> {
	@:railsColumn public var title:String;
}
