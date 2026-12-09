import views.ModelScopeMismatchView;

// Entry point for the negative fixture `views.ModelScopeMismatchView`.
class InvalidFormModelScopeMismatchMain {
	static function main():Void {
		var view:Class<ModelScopeMismatchView> = ModelScopeMismatchView;
		Sys.println(view != null);
	}
}
