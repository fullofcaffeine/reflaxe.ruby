package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkEventHandlerLocals = {
	var code:String;
}

// Negative fixture: this file must NOT compile.
//
// The browser runs an `on*` attribute value as script after it decodes the
// HTML escaping, so a plain `String` must not reach an inline handler.

@:railsTemplate("invalid/_unsafe_sink_event_handler")
@:railsTemplateAst("render")
class UnsafeSinkEventHandlerView {
	public static function render(locals:UnsafeSinkEventHandlerLocals):HtmlNode {
		return <button onclick=${locals.code}>Run</button>;
	}
}
