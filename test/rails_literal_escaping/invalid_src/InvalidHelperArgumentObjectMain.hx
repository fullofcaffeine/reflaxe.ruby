import views.HelperArgumentObjectView;

// Entry point for the negative fixture `views.HelperArgumentObjectView`.
class InvalidHelperArgumentObjectMain {
	static function main():Void {
		var view:Class<HelperArgumentObjectView> = HelperArgumentObjectView;
		Sys.println(view != null);
	}
}
