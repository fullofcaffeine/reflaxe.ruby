package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkHelperFormActionLocals = {
	var target:String;
}

// Negative fixture: this file must NOT compile.
//
// View-local markup helpers are lowered into the same ERB, so the sink rules
// apply to their bodies too. `action` is a URL sink like `href`.

@:railsTemplate("invalid/_unsafe_sink_helper_form_action")
@:railsTemplateAst("render")
class UnsafeSinkHelperFormActionView {
	static function postForm(target:String):HtmlNode {
		return <form action=${target} method="post"></form>;
	}

	public static function render(locals:UnsafeSinkHelperFormActionLocals):HtmlNode {
		return <section>${postForm(locals.target)}</section>;
	}
}
