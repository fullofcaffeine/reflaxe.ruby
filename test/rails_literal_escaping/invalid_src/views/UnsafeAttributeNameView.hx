package views;

import rails.action_view.HtmlAttr;
import rails.action_view.HtmlNode;

typedef UnsafeAttributeNameLocals = {
	var name:String;
}

// Negative fixture: this file must NOT compile.
//
// HHX never produces an attribute name with a space or `=`, but a hand-built
// `HtmlAttr` value can. The name is written into the ERB as markup, so this
// name would add a second, unescaped attribute. The compiler must reject it.

@:railsTemplate("invalid/_unsafe_attribute_name")
@:railsTemplateAst("render")
class UnsafeAttributeNameView {
	public static function render(locals:UnsafeAttributeNameLocals):HtmlNode {
		return HtmlNode.Element("p", [HtmlAttr.Static("title onclick=alert(1) data-x", "value")], []);
	}
}
