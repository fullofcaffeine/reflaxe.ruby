package views;

import rails.I18n;
import rails.action_view.HtmlNode;

@:railsTemplate("layouts/application")
class ApplicationLayoutView {
	public static function render():HtmlNode {
		return <>
			<doctype_html />
			<html lang=${I18n.locale}>
				<head>
					<title>RailsHx Todoapp</title>
					<meta name="viewport" content="width=device-width,initial-scale=1" />
					<csrf_meta_tags />
					<csp_meta_tag />
					<yield_content name="head" />
					<stylesheet_link_tag name="application" data-turbo-track="reload" />
					<javascript_importmap_tags />
				</head>
				<body>
					<rails_yield />
				</body>
			</html>
		</>;
	}
}
