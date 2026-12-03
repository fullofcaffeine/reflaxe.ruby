package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkAutoDiscoveryUrlLocals = {
	var feedUrl:String;
}

// Negative fixture: this file must NOT compile.
//
// The `auto_discovery_link_tag` URL follows the URL rule.

@:railsTemplate("invalid/_unsafe_sink_auto_discovery_url")
@:railsTemplateAst("render")
class UnsafeSinkAutoDiscoveryUrlView {
	public static function render(locals:UnsafeSinkAutoDiscoveryUrlLocals):HtmlNode {
		return <auto_discovery_link_tag type="atom" url=${locals.feedUrl} />;
	}
}
