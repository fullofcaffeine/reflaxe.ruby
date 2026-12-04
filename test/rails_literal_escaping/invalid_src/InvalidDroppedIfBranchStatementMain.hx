import views.DroppedIfBranchStatementView;

// Entry point for the negative fixture `views.DroppedIfBranchStatementView`.
class InvalidDroppedIfBranchStatementMain {
	static function main():Void {
		var view:Class<DroppedIfBranchStatementView> = DroppedIfBranchStatementView;
		Sys.println(view != null);
	}
}
