import views.DroppedStatementView;

// Entry point for the negative fixture `views.DroppedStatementView`.
class InvalidDroppedStatementMain {
	static function main():Void {
		var view:Class<DroppedStatementView> = DroppedStatementView;
		Sys.println(view != null);
	}
}
