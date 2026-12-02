import views.UnsafeSinkStyleBodyView;

// Entry point for the negative fixture `views.UnsafeSinkStyleBodyView`.
class InvalidSinkStyleBodyMain {
	static function main():Void {
		var view:Class<UnsafeSinkStyleBodyView> = UnsafeSinkStyleBodyView;
		Sys.println(view != null);
	}
}
