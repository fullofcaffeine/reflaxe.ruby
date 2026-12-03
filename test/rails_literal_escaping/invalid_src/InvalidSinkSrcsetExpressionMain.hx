import views.UnsafeSinkSrcsetExpressionView;

// Entry point for the negative fixture `views.UnsafeSinkSrcsetExpressionView`.
class InvalidSinkSrcsetExpressionMain {
	static function main():Void {
		var view:Class<UnsafeSinkSrcsetExpressionView> = UnsafeSinkSrcsetExpressionView;
		Sys.println(view != null);
	}
}
