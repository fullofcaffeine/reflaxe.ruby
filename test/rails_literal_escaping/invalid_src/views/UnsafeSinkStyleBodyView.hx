package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkStyleBodyLocals = {
	var color:String;
}

// Negative fixture: this file must NOT compile.
//
// `${...}` inside `<style>` is HTML-escaped, which is not CSS escaping: the
// value can close the rule and add its own. The compiler must reject
// expression text in a style body.

@:railsTemplate("invalid/_unsafe_sink_style_body")
@:railsTemplateAst("render")
class UnsafeSinkStyleBodyView {
	public static function render(locals:UnsafeSinkStyleBodyLocals):HtmlNode {
		return <style>.badge { color: ${locals.color}; }</style>;
	}
}
