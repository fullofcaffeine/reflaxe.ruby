import views.DroppedMarkupHelperStatementView;

// Entry point for the negative fixture `views.DroppedMarkupHelperStatementView`.
class InvalidDroppedMarkupHelperStatementMain {
	static function main():Void {
		var view:Class<DroppedMarkupHelperStatementView> = DroppedMarkupHelperStatementView;
		Sys.println(view != null);
	}
}
