import views.SameModelFormView;

// Entry point for the positive fixture `views.SameModelFormView`.
class FormScopeMain {
	static function main():Void {
		var view:Class<SameModelFormView> = SameModelFormView;
		Sys.println(view != null);
	}
}
