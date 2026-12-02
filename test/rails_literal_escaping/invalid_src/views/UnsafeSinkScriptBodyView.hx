package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkScriptBodyLocals = {
	var name:String;
}

// Negative fixture: this file must NOT compile.
//
// `${...}` inside `<script>` becomes `<%= ... %>`. ERB HTML-escapes that
// output, which does not stop a value such as `";alert(1)//` from ending the
// JavaScript string. The compiler must reject expression text in a script body.

@:railsTemplate("invalid/_unsafe_sink_script_body")
@:railsTemplateAst("render")
class UnsafeSinkScriptBodyView {
	public static function render(locals:UnsafeSinkScriptBodyLocals):HtmlNode {
		return <script>window.railshxName = "${locals.name}";</script>;
	}
}
