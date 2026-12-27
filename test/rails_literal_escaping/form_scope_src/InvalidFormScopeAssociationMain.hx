import views.CrossModelAssociationErrorsView;

// Entry point for the negative fixture `views.CrossModelAssociationErrorsView`.
class InvalidFormScopeAssociationMain {
	static function main():Void {
		var view:Class<CrossModelAssociationErrorsView> = CrossModelAssociationErrorsView;
		Sys.println(view != null);
	}
}
