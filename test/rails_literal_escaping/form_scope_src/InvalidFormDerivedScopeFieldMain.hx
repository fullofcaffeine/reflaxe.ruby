import views.DerivedScopeCrossFieldView;

// Entry point for the negative fixture `views.DerivedScopeCrossFieldView`.
class InvalidFormDerivedScopeFieldMain {
	static function main():Void {
		var view:Class<DerivedScopeCrossFieldView> = DerivedScopeCrossFieldView;
		Sys.println(view != null);
	}
}
