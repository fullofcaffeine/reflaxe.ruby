import views.UnsafeSinkLinkToUrlView;

// Entry point for the negative fixture `views.UnsafeSinkLinkToUrlView`.
class InvalidSinkLinkToUrlMain {
	static function main():Void {
		var view:Class<UnsafeSinkLinkToUrlView> = UnsafeSinkLinkToUrlView;
		Sys.println(view != null);
	}
}
