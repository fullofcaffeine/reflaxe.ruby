import views.RecursiveHelperView;

// Entry point for the negative fixture `views.RecursiveHelperView`.
class InvalidRecursiveHelperMain {
	static function main():Void {
		var view:Class<RecursiveHelperView> = RecursiveHelperView;
		Sys.println(view != null);
	}
}
