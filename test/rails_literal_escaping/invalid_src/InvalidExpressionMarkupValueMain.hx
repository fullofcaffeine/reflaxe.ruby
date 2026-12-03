import views.UnsafeExpressionMarkupValueView;

// Entry point for the negative fixture `views.UnsafeExpressionMarkupValueView`.
class InvalidExpressionMarkupValueMain {
	static function main():Void {
		var view:Class<UnsafeExpressionMarkupValueView> = UnsafeExpressionMarkupValueView;
		Sys.println(view != null);
	}
}
