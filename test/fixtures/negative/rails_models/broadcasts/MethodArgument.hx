import rails.active_record.Base;
import rails.turbo.StreamName;

@:railsModel("method_arguments")
class MethodArgument extends Base<MethodArgument> {
	@:railsColumn public var title:String;

	@:broadcastsRefreshes
	function changes(part:String):StreamName<MethodArgument>
		return StreamName.recordPart(this, part);
}
