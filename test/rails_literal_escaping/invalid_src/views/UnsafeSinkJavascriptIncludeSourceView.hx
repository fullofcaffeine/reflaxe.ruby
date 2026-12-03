package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkJavascriptIncludeSourceLocals = {
	var scriptName:String;
}

// Negative fixture: this file must NOT compile.
//
// The `javascript_include_tag` source is a script source. A `String`
// expression, even with a literal prefix, lets a user pick the file that runs.

@:railsTemplate("invalid/_unsafe_sink_javascript_include_source")
@:railsTemplateAst("render")
class UnsafeSinkJavascriptIncludeSourceView {
	public static function render(locals:UnsafeSinkJavascriptIncludeSourceLocals):HtmlNode {
		return <javascript_include_tag src=${"/packs/" + locals.scriptName} />;
	}
}
