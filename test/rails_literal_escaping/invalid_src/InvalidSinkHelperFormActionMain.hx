import views.UnsafeSinkHelperFormActionView;

// Entry point for the negative fixture `views.UnsafeSinkHelperFormActionView`.
class InvalidSinkHelperFormActionMain {
	static function main():Void {
		var view:Class<UnsafeSinkHelperFormActionView> = UnsafeSinkHelperFormActionView;
		Sys.println(view != null);
	}
}
