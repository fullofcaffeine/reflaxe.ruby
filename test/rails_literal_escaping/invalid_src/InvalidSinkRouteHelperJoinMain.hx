import views.UnsafeSinkRouteHelperJoinView;

// Entry point for the negative fixture `views.UnsafeSinkRouteHelperJoinView`.
class InvalidSinkRouteHelperJoinMain {
	static function main():Void {
		var view:Class<UnsafeSinkRouteHelperJoinView> = UnsafeSinkRouteHelperJoinView;
		Sys.println(view != null);
	}
}
