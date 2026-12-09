import views.CrossModelBoundFieldView;

// Entry point for the negative fixture `views.CrossModelBoundFieldView`.
class InvalidFormModelBoundFieldMain {
	static function main():Void {
		var view:Class<CrossModelBoundFieldView> = CrossModelBoundFieldView;
		Sys.println(view != null);
	}
}
