package views;

import rails.action_view.HtmlNode;

@:railsTemplate("layouts/application")
class ApplicationLayoutView {
	public static function render():HtmlNode {
		return <>
			<doctype_html />
			<html>
				<head>
					<title>Typed ActionCable</title>
					<csrf_meta_tags />
					<javascript_importmap_tags />
				</head>
				<body>
					<rails_yield />
				</body>
			</html>
		</>;
	}
}
