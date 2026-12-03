import views.UnsafeSinkJavascriptIncludeSourceView;

// Entry point for the negative fixture `views.UnsafeSinkJavascriptIncludeSourceView`.
class InvalidSinkJavascriptIncludeSourceMain {
	static function main():Void {
		var view:Class<UnsafeSinkJavascriptIncludeSourceView> = UnsafeSinkJavascriptIncludeSourceView;
		Sys.println(view != null);
	}
}
