import views.UnsafeSinkEventHandlerView;

// Entry point for the negative fixture `views.UnsafeSinkEventHandlerView`.
class InvalidSinkEventHandlerMain {
	static function main():Void {
		var view:Class<UnsafeSinkEventHandlerView> = UnsafeSinkEventHandlerView;
		Sys.println(view != null);
	}
}
