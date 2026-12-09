import views.RefLabelLinkToView;

// Entry point for the negative fixture `views.RefLabelLinkToView`.
class InvalidRefLabelLinkToMain {
	static function main():Void {
		var view:Class<RefLabelLinkToView> = RefLabelLinkToView;
		Sys.println(view != null);
	}
}
