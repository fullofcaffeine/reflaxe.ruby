package views;

import rails.action_view.HtmlNode;

typedef NestedRecursiveHelperLocals = {
	var count:Int;
	var open:Bool;
}

// Negative fixture: this file must NOT compile. The helper calls itself, and
// its call is in a nested ternary, which the ordinary compiler lowers.

@:railsTemplate("invalid/_nested_recursive_helper")
@:railsTemplateAst("render")
class NestedRecursiveHelperView {
	static function dots(count:Int):String {
		return count < 1 ? "" : dots(count - 1) + ".";
	}

	public static function render(locals:NestedRecursiveHelperLocals):HtmlNode {
		return <p>${locals.open ? (locals.count > 2 ? dots(locals.count) : "few") : "none"}</p>;
	}
}
