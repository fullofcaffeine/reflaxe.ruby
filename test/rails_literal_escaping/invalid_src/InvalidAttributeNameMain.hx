import views.UnsafeAttributeNameView;

// Entry point for the negative fixture `views.UnsafeAttributeNameView`.
class InvalidAttributeNameMain {
	static function main():Void {
		var view:Class<UnsafeAttributeNameView> = UnsafeAttributeNameView;
		Sys.println(view != null);
	}
}
