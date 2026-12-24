package views;

import rails.action_view.HtmlNode;

@:railsTemplate("layouts/plain")
class PlainLayoutView {
	public static function render():HtmlNode {
		return <html>
			<body><rails_yield /></body>
		</html>;
	}
}
