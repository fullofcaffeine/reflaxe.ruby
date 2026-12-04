import views.CrossModelFacadeView;

// Entry point for the negative fixture `views.CrossModelFacadeView`.
class InvalidFormScopeFacadeMain {
	static function main():Void {
		var view:Class<CrossModelFacadeView> = CrossModelFacadeView;
		Sys.println(view != null);
	}
}
