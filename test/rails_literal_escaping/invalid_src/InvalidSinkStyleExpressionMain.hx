import views.UnsafeSinkStyleExpressionView;

// Entry point for the negative fixture `views.UnsafeSinkStyleExpressionView`.
class InvalidSinkStyleExpressionMain {
	static function main():Void {
		var view:Class<UnsafeSinkStyleExpressionView> = UnsafeSinkStyleExpressionView;
		Sys.println(view != null);
	}
}
