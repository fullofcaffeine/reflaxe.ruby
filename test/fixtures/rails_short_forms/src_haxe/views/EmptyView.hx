package views;

import rails.action_view.HtmlNode;

@:railsTemplate("documents/empty")
class EmptyView {
	public static function render():HtmlNode {
		return <p>No documents.</p>;
	}
}
