package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkHrefMemberLocals = {
	var website:String;
}

// Negative fixture: this file must NOT compile.
//
// A String member prints as working Ruby in a view (`website.downcase()`), and
// that does not relax the URL rule: the result can still be `javascript:...`.

@:railsTemplate("invalid/_unsafe_sink_href_member")
@:railsTemplateAst("render")
class UnsafeSinkHrefMemberView {
	public static function render(locals:UnsafeSinkHrefMemberLocals):HtmlNode {
		return <a href=${locals.website.toLowerCase()}>Website</a>;
	}
}
