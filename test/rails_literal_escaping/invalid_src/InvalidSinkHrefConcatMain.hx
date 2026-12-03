import views.UnsafeSinkHrefConcatView;

// Entry point for the negative fixture `views.UnsafeSinkHrefConcatView`.
class InvalidSinkHrefConcatMain {
	static function main():Void {
		var view:Class<UnsafeSinkHrefConcatView> = UnsafeSinkHrefConcatView;
		Sys.println(view != null);
	}
}
