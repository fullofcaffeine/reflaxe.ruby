import views.DroppedForStatementView;

// Entry point for the negative fixture `views.DroppedForStatementView`.
class InvalidDroppedForStatementMain {
	static function main():Void {
		var view:Class<DroppedForStatementView> = DroppedForStatementView;
		Sys.println(view != null);
	}
}
