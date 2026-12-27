import rails.active_record.Base;
import rails.turbo.StreamName;

@:railsModel("on_statics")
class OnStatic extends Base<OnStatic> {
	@:railsColumn public var title:String;

	@:broadcastsRefreshes
	static function changes():StreamName<OnStatic>
		return StreamName.named("changes");
}
