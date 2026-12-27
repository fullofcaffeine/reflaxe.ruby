import views.UnknownModelFormView;

// Entry point for the negative fixture `views.UnknownModelFormView`.
class InvalidFormUnknownModelMain {
	static function main():Void {
		var view:Class<UnknownModelFormView> = UnknownModelFormView;
		Sys.println(view != null);
	}
}
