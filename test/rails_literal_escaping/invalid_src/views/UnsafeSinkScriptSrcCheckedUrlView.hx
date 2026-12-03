package views;

import rails.action_view.HtmlNode;
import rails.action_view.SafeUrl;

typedef UnsafeSinkScriptSrcCheckedUrlLocals = {
	var scriptUrl:String;
}

// Negative fixture: this file must NOT compile.
//
// `<script src>` names code that the browser runs. `SafeUrl.checked` only
// pins the scheme, so a user could still pick any `https:` file; the compiler
// must ask for a literal or a `TrustedScript`.

@:railsTemplate("invalid/_unsafe_sink_script_src_checked_url")
@:railsTemplateAst("render")
class UnsafeSinkScriptSrcCheckedUrlView {
	public static function render(locals:UnsafeSinkScriptSrcCheckedUrlLocals):HtmlNode {
		return <script src=${SafeUrl.checked(locals.scriptUrl)}></script>;
	}
}
