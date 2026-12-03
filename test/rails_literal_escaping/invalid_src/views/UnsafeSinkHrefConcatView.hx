package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkHrefConcatLocals = {
	var website:String;
	var noteId:Int;
}

// Negative fixture: this file must NOT compile.
//
// A concatenation is printed as one Ruby interpolated string, and that does
// not relax the URL rule: this value starts with user data, so it can still
// be `javascript:...`. Only a literal scheme or path prefix pins the scheme.

@:railsTemplate("invalid/_unsafe_sink_href_concat")
@:railsTemplateAst("render")
class UnsafeSinkHrefConcatView {
	public static function render(locals:UnsafeSinkHrefConcatLocals):HtmlNode {
		return <a href=${locals.website + "/notes/" + locals.noteId}>Website</a>;
	}
}
