package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkHrefSlashPrefixLocals = {
	var next:String;
}

// Negative fixture: this file must NOT compile.
//
// A literal `/` prefix pins the scheme and not the origin. When `next` is
// `/evil.example` the link is `//evil.example`, a protocol-relative URL to
// another host. A longer literal segment such as `"/notes/" + next` is safe.

@:railsTemplate("invalid/_unsafe_sink_href_slash_prefix")
@:railsTemplateAst("render")
class UnsafeSinkHrefSlashPrefixView {
	public static function render(locals:UnsafeSinkHrefSlashPrefixLocals):HtmlNode {
		return <a href=${"/" + locals.next}>Continue</a>;
	}
}
