import views.UnsafeSinkJavascriptTagContentView;

// Entry point for the negative fixture `views.UnsafeSinkJavascriptTagContentView`.
class InvalidSinkJavascriptTagContentMain {
	static function main():Void {
		var view:Class<UnsafeSinkJavascriptTagContentView> = UnsafeSinkJavascriptTagContentView;
		Sys.println(view != null);
	}
}
