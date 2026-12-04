import views.DroppedNodeBlockStatementView;

// Entry point for the negative fixture `views.DroppedNodeBlockStatementView`.
class InvalidDroppedNodeBlockStatementMain {
	static function main():Void {
		var view:Class<DroppedNodeBlockStatementView> = DroppedNodeBlockStatementView;
		Sys.println(view != null);
	}
}
