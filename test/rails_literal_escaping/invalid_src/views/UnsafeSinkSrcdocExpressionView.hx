package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkSrcdocExpressionLocals = {
	var document:String;
}

// Negative fixture: this file must NOT compile.
//
// `srcdoc` holds a whole HTML document. The browser decodes the escaped
// attribute value and parses it as markup, so only a literal is accepted.

@:railsTemplate("invalid/_unsafe_sink_srcdoc_expression")
@:railsTemplateAst("render")
class UnsafeSinkSrcdocExpressionView {
	public static function render(locals:UnsafeSinkSrcdocExpressionLocals):HtmlNode {
		return <iframe srcdoc=${locals.document}></iframe>;
	}
}
