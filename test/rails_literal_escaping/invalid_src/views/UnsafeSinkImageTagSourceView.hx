package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkImageTagSourceLocals = {
	var avatarUrl:String;
}

// Negative fixture: this file must NOT compile.
//
// The `image_tag` source follows the URL rule: a plain `String` must
// become a `SafeUrl` first.

@:railsTemplate("invalid/_unsafe_sink_image_tag_source")
@:railsTemplateAst("render")
class UnsafeSinkImageTagSourceView {
	public static function render(locals:UnsafeSinkImageTagSourceLocals):HtmlNode {
		return <image_tag src=${locals.avatarUrl} alt="Avatar" />;
	}
}
