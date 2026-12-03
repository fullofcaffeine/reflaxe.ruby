import views.UnsafeSinkImageTagSourceView;

// Entry point for the negative fixture `views.UnsafeSinkImageTagSourceView`.
class InvalidSinkImageTagSourceMain {
	static function main():Void {
		var view:Class<UnsafeSinkImageTagSourceView> = UnsafeSinkImageTagSourceView;
		Sys.println(view != null);
	}
}
