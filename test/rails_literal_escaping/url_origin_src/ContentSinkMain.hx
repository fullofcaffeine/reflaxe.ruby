import views.ContentSinkView;

/** Entry point for `views.ContentSinkView`; the smoke test selects one sink with `-D content_sink=...`. **/
class ContentSinkMain {
	static function main():Void {
		var view:Class<ContentSinkView> = null;
		Sys.println(view == null);
	}
}
