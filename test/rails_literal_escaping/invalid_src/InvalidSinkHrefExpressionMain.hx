import views.UnsafeSinkHrefExpressionView;

// Entry point for the negative fixture `views.UnsafeSinkHrefExpressionView`.
class InvalidSinkHrefExpressionMain {
	static function main():Void {
		var view:Class<UnsafeSinkHrefExpressionView> = UnsafeSinkHrefExpressionView;
		Sys.println(view != null);
	}
}
