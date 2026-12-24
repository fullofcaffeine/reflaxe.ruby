package client;

// The browser build owns this package. The server build cannot compile it.
class Boot {
	static function main() {
		js.Browser.document.title = "Documents";
	}
}
