package views;

import rails.action_view.HtmlNode;

typedef RecursiveHelperLocals = {
	var count:Int;
}

// Negative fixture: this file must NOT compile.
//
// The compiler writes the body of a view-local helper in place of its call, so
// a helper that calls itself has no end. The template printer inlines this
// call. `NestedRecursiveHelperView` has one that the ordinary compiler lowers.

@:railsTemplate("invalid/_recursive_helper")
@:railsTemplateAst("render")
class RecursiveHelperView {
	static function stars(count:Int):String {
		return count < 1 ? "" : "*" + stars(count - 1);
	}

	public static function render(locals:RecursiveHelperLocals):HtmlNode {
		return <p title=${stars(locals.count)}>Stars</p>;
	}
}
