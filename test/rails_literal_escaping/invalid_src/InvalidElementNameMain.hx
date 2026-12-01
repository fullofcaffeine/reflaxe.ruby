import views.UnsafeElementNameView;

// Entry point for the negative fixture `views.UnsafeElementNameView`.
class InvalidElementNameMain {
	static function main():Void {
		var view:Class<UnsafeElementNameView> = UnsafeElementNameView;
		Sys.println(view != null);
	}
}
