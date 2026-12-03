import views.UnsafeSinkSrcsetLiteralScriptUrlView;

// Entry point for the negative fixture `views.UnsafeSinkSrcsetLiteralScriptUrlView`.
class InvalidSinkSrcsetLiteralScriptUrlMain {
	static function main():Void {
		var view:Class<UnsafeSinkSrcsetLiteralScriptUrlView> = UnsafeSinkSrcsetLiteralScriptUrlView;
		Sys.println(view != null);
	}
}
