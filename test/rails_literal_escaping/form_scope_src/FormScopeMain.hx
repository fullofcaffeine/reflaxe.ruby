import views.DerivedScopeFormView;
import views.ModelBoundFormView;
import views.SameModelFormView;
import views.StringLabelView;

// Entry point for the positive fixtures `views.SameModelFormView`,
// `views.ModelBoundFormView`, `views.DerivedScopeFormView` and
// `views.StringLabelView`.
class FormScopeMain {
	static function main():Void {
		var view:Class<SameModelFormView> = SameModelFormView;
		var boundView:Class<ModelBoundFormView> = ModelBoundFormView;
		var derivedView:Class<DerivedScopeFormView> = DerivedScopeFormView;
		var labelView:Class<StringLabelView> = StringLabelView;
		Sys.println(view != null && boundView != null && derivedView != null && labelView != null);
	}
}
