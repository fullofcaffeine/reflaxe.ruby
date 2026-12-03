package views;

import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// A literal `srcset` is checked per candidate: the second candidate here
// spells a script scheme with mixed case and a leading space.
@:railsTemplate("invalid/_unsafe_sink_srcset_literal_script_url")
@:railsTemplateAst("render")
class UnsafeSinkSrcsetLiteralScriptUrlView {
	public static function render():HtmlNode {
		return <img src="/hostile.png" srcset="/hostile.png 1x, JavaScript:alert(1) 2x" alt="note" />;
	}
}
