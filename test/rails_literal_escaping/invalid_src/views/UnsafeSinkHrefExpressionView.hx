package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkHrefExpressionLocals = {
	var website:String;
}

// Negative fixture: this file must NOT compile.
//
// A `String` in `href` can be `javascript:...`; HTML escaping keeps it intact
// and the browser runs it on click. The compiler must ask for a route helper,
// a literal, or a `SafeUrl`.

@:railsTemplate("invalid/_unsafe_sink_href_expression")
@:railsTemplateAst("render")
class UnsafeSinkHrefExpressionView {
	public static function render(locals:UnsafeSinkHrefExpressionLocals):HtmlNode {
		return <a href=${locals.website}>Website</a>;
	}
}
