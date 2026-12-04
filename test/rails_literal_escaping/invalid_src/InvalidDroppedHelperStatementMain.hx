import views.DroppedHelperStatementView;

// Entry point for the negative fixture `views.DroppedHelperStatementView`.
class InvalidDroppedHelperStatementMain {
	static function main():Void {
		var view:Class<DroppedHelperStatementView> = DroppedHelperStatementView;
		Sys.println(view != null);
	}
}
