import views.UnsafeSinkSafeSrcsetPlainUrlView;

// Entry point for the negative fixture `views.UnsafeSinkSafeSrcsetPlainUrlView`.
class InvalidSinkSafeSrcsetPlainUrlMain {
	static function main():Void {
		var view:Class<UnsafeSinkSafeSrcsetPlainUrlView> = UnsafeSinkSafeSrcsetPlainUrlView;
		Sys.println(view != null);
	}
}
