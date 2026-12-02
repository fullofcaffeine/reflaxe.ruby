package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkLinkToUrlLocals = {
	var website:String;
}

// Negative fixture: this file must NOT compile.
//
// Rails `link_to` does not check URL schemes, so `<link_to url=...>` is the
// same sink as a raw `href`.

@:railsTemplate("invalid/_unsafe_sink_link_to_url")
@:railsTemplateAst("render")
class UnsafeSinkLinkToUrlView {
	public static function render(locals:UnsafeSinkLinkToUrlLocals):HtmlNode {
		return <link_to text="Website" url=${locals.website} />;
	}
}
