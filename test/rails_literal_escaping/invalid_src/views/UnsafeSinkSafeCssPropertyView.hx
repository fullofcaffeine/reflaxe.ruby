package views;

import rails.action_view.HtmlNode;
import rails.action_view.SafeCss;

typedef UnsafeSinkSafeCssPropertyLocals = {
	var accent:String;
}

// Negative fixture: this file must NOT compile.
//
// `SafeCss.declarations` checks property names at compile time, so a name
// cannot carry a second declaration.

@:railsTemplate("invalid/_unsafe_sink_safe_css_property")
@:railsTemplateAst("render")
class UnsafeSinkSafeCssPropertyView {
	public static function render(locals:UnsafeSinkSafeCssPropertyLocals):HtmlNode {
		return <p style=${SafeCss.declarations({"color: red; background": locals.accent})}>Note</p>;
	}
}
