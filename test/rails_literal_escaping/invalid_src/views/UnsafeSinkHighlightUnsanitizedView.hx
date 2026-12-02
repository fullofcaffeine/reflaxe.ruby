package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkHighlightUnsanitizedLocals = {
	var body:String;
}

// Negative fixture: this file must NOT compile.
//
// `highlight(..., sanitize: false)` prints its text as raw HTML. Turning the
// sanitizer off is only accepted for a string literal text.

@:railsTemplate("invalid/_unsafe_sink_highlight_unsanitized")
@:railsTemplateAst("render")
class UnsafeSinkHighlightUnsanitizedView {
	public static function render(locals:UnsafeSinkHighlightUnsanitizedLocals):HtmlNode {
		return <highlight text=${locals.body} phrase="note" sanitize=${false} />;
	}
}
