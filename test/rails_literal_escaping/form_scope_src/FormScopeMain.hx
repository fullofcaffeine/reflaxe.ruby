import views.ModelBoundFormView;
import views.SameModelFormView;

// Entry point for the positive fixtures `views.SameModelFormView` and
// `views.ModelBoundFormView`.
class FormScopeMain {
	static function main():Void {
		var view:Class<SameModelFormView> = SameModelFormView;
		var boundView:Class<ModelBoundFormView> = ModelBoundFormView;
		Sys.println(view != null && boundView != null);
	}
}
