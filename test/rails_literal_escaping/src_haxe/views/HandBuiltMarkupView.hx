package views;

import rails.action_view.HtmlAttr;
import rails.action_view.HtmlNode;

typedef HandBuiltMarkupLocals = {}

// Hostile literals in hand-built `HtmlNode` values.
//
// HHX checks markup as it parses it. A hand-built `HtmlNode` tree skips that
// parser, and the printer joins adjacent nodes with no separator. The two text
// nodes below would join into `<%= 6 * 7 %>` and run Ruby if the printer
// checked each text node alone. The smoke test renders this template and
// checks that the browser text is the joined Haxe text, not `42`.

@:railsTemplate("hostile/_hand_built")
@:railsTemplateAst("render")
class HandBuiltMarkupView {
	public static function render(locals:HandBuiltMarkupLocals):HtmlNode {
		return HtmlNode.Element("p", [HtmlAttr.Static("id", "adjacent-text")], [HtmlNode.Fragment([HtmlNode.Text("<"), HtmlNode.Text("%= 6 * 7 %>")])]);
	}
}
