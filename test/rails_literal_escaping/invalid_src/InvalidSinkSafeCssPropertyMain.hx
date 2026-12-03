import views.UnsafeSinkSafeCssPropertyView;

// Entry point for the negative fixture `views.UnsafeSinkSafeCssPropertyView`.
class InvalidSinkSafeCssPropertyMain {
	static function main():Void {
		var view:Class<UnsafeSinkSafeCssPropertyView> = UnsafeSinkSafeCssPropertyView;
		Sys.println(view != null);
	}
}
