import rails.action_view.H;

/** Each statement gives one asset or link helper an argument of the wrong type. **/
class Main {
	static function main() {
		H.pictureTag(42, []);
		H.faviconLinkTag(42, []);
		H.preloadLinkTag(42, []);
		H.javascriptIncludeTag(42, []);
		H.autoDiscoveryLinkTag("rss", 42, []);
		H.audioTag(42, []);
		H.videoTag(42, []);
		H.phoneTo(42, null, []);
		H.smsTo(42, null, []);
	}
}
