import views.CrossModelNestedFieldView;

// Entry point for the negative fixture `views.CrossModelNestedFieldView`.
class InvalidFormScopeNestedFieldMain {
	static function main():Void {
		var view:Class<CrossModelNestedFieldView> = CrossModelNestedFieldView;
		Sys.println(view != null);
	}
}
