import views.ModelBoundFormView;
import views.SameModelFormView;
import views.StringLabelView;

// Entry point for the positive fixtures `views.SameModelFormView`,
// `views.ModelBoundFormView` and `views.StringLabelView`.
class FormScopeMain {
	static function main():Void {
		var view:Class<SameModelFormView> = SameModelFormView;
		var boundView:Class<ModelBoundFormView> = ModelBoundFormView;
		var labelView:Class<StringLabelView> = StringLabelView;
		Sys.println(view != null && boundView != null && labelView != null);
	}
}
