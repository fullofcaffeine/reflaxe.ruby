import views.NestedRecursiveHelperView;

// Entry point for the negative fixture `views.NestedRecursiveHelperView`.
class InvalidNestedRecursiveHelperMain {
	static function main():Void {
		var view:Class<NestedRecursiveHelperView> = NestedRecursiveHelperView;
		Sys.println(view != null);
	}
}
