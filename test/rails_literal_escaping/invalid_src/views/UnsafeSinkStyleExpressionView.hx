package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkStyleExpressionLocals = {
	var accent:String;
}

// Negative fixture: this file must NOT compile.
//
// `style=${...}` with a `String` is CSS injection: HTML escaping keeps
// `red; background: url(//evil.example)` intact. The compiler must ask for a
// literal or a `SafeCss`.

@:railsTemplate("invalid/_unsafe_sink_style_expression")
@:railsTemplateAst("render")
class UnsafeSinkStyleExpressionView {
	public static function render(locals:UnsafeSinkStyleExpressionLocals):HtmlNode {
		return <p style=${"color: " + locals.accent}>Note</p>;
	}
}
