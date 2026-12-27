import rails.active_record.Base;

@:railsModel("on_classes")
@:broadcastsRefreshes("boards")
class OnClass extends Base<OnClass> {
	@:railsColumn public var title:String;
}
