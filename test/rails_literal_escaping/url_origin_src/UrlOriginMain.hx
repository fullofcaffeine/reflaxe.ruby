import views.PinnedUrlView;

/** Entry point for `views.PinnedUrlView`, which must compile without a message. **/
class UrlOriginMain {
	static function main():Void {
		var view:Class<PinnedUrlView> = null;
		Sys.println(view == null);
	}
}
