package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkSrcsetExpressionLocals = {
	var images:String;
}

// Negative fixture: this file must NOT compile.
//
// `srcset` is a list of URLs. A `String` could add candidates that point
// anywhere, so the compiler must ask for a literal or a `SafeSrcset`.

@:railsTemplate("invalid/_unsafe_sink_srcset_expression")
@:railsTemplateAst("render")
class UnsafeSinkSrcsetExpressionView {
	public static function render(locals:UnsafeSinkSrcsetExpressionLocals):HtmlNode {
		return <img src="/hostile.png" srcset=${locals.images} alt="note" />;
	}
}
