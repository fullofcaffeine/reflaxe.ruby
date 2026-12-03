import views.UnsafeSinkRouteHelperSlashJoinView;

// Entry point for the negative fixture `views.UnsafeSinkRouteHelperSlashJoinView`.
class InvalidSinkRouteHelperSlashJoinMain {
	static function main():Void {
		var view:Class<UnsafeSinkRouteHelperSlashJoinView> = UnsafeSinkRouteHelperSlashJoinView;
		Sys.println(view != null);
	}
}
