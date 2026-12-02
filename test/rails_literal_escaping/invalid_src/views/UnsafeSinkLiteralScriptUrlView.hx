package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkLiteralScriptUrlLocals = {}

// Negative fixture: this file must NOT compile.
//
// A literal URL is checked at compile time. Browsers ignore case, leading
// spaces, and tab characters when they read the scheme, so this value is a
// `javascript:` URL.

@:railsTemplate("invalid/_unsafe_sink_literal_script_url")
@:railsTemplateAst("render")
class UnsafeSinkLiteralScriptUrlView {
	public static function render(locals:UnsafeSinkLiteralScriptUrlLocals):HtmlNode {
		return <a href=${" jaVa\tscript:alert(1)"}>Run</a>;
	}
}
