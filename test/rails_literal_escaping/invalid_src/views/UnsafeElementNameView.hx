package views;

import rails.action_view.HtmlNode;

typedef UnsafeElementNameLocals = {}

// Negative fixture: this file must NOT compile.
//
// HHX never produces an element name with `%`, but a hand-built `HtmlNode`
// value can. The printer writes `<` + name, so this name would open the ERB
// tag `<%`id`.display%>` and run a shell command at render time. The compiler
// must reject it.

@:railsTemplate("invalid/_unsafe_element_name")
@:railsTemplateAst("render")
class UnsafeElementNameView {
	public static function render(locals:UnsafeElementNameLocals):HtmlNode {
		return HtmlNode.Element("%`id`.display%", [], []);
	}
}
