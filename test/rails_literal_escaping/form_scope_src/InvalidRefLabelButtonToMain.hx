import views.RefLabelButtonToView;

// Entry point for the negative fixture `views.RefLabelButtonToView`.
class InvalidRefLabelButtonToMain {
	static function main():Void {
		var view:Class<RefLabelButtonToView> = RefLabelButtonToView;
		Sys.println(view != null);
	}
}
