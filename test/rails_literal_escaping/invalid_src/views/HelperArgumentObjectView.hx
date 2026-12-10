package views;

import rails.action_view.HtmlNode;

typedef HelperArgumentObjectLocals = {
	var count:Int;
}

// Negative fixture: this file must NOT compile.
//
// A view-local helper is inlined: the template printer writes the caller's
// argument (`(count)`) in place of each read of `total`. The object literal
// goes to the ordinary Ruby compiler, which cannot see that substitution and
// would print the Haxe name `total`, which the template does not define.

@:railsTemplate("invalid/_helper_argument_object")
@:railsTemplateAst("render")
class HelperArgumentObjectView {
	static function payload(total:Int):String {
		return haxe.Json.stringify({total: total});
	}

	public static function render(locals:HelperArgumentObjectLocals):HtmlNode {
		return <p data-payload=${payload(locals.count)}>Payload</p>;
	}
}
