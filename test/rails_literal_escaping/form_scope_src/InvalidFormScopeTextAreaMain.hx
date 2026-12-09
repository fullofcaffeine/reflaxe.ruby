import views.CrossModelTextAreaView;

// Entry point for the negative fixture `views.CrossModelTextAreaView`.
class InvalidFormScopeTextAreaMain {
	static function main():Void {
		var view:Class<CrossModelTextAreaView> = CrossModelTextAreaView;
		Sys.println(view != null);
	}
}
