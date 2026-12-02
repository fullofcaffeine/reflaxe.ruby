import views.UnsafeSinkHighlightUnsanitizedView;

// Entry point for the negative fixture `views.UnsafeSinkHighlightUnsanitizedView`.
class InvalidSinkHighlightUnsanitizedMain {
	static function main():Void {
		var view:Class<UnsafeSinkHighlightUnsanitizedView> = UnsafeSinkHighlightUnsanitizedView;
		Sys.println(view != null);
	}
}
