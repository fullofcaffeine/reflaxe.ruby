import views.UnsafeExpressionNoEmitCallView;

// Entry point for the negative fixture `views.UnsafeExpressionNoEmitCallView`.
class InvalidExpressionNoEmitCallMain {
	static function main():Void {
		var view:Class<UnsafeExpressionNoEmitCallView> = UnsafeExpressionNoEmitCallView;
		Sys.println(view != null);
	}
}
