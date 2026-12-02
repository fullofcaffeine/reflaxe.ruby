package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkJavascriptTagContentLocals = {
	var code:String;
}

// Negative fixture: this file must NOT compile.
//
// Rails prints `javascript_tag` content without escaping, so a plain `String`
// would run as script. Only a string literal or `TrustedScript` is accepted.

@:railsTemplate("invalid/_unsafe_sink_javascript_tag_content")
@:railsTemplateAst("render")
class UnsafeSinkJavascriptTagContentView {
	public static function render(locals:UnsafeSinkJavascriptTagContentLocals):HtmlNode {
		return <javascript_tag content=${locals.code} />;
	}
}
