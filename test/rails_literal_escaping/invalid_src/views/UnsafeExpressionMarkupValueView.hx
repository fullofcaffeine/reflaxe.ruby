package views;

import rails.action_view.H;
import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// `H.javascriptTag(...)` is compile-time markup (`HtmlNode.JavascriptTag`).
// Inside an attribute expression there is no place to lower it as a node, and
// printing it would emit `Rails::ActionView::HtmlNode.javascript_tag(...)`, a
// NameError when Rails renders the template.
@:railsTemplate("invalid/_unsafe_expression_markup_value")
@:railsTemplateAst("render")
class UnsafeExpressionMarkupValueView {
	public static function render():HtmlNode {
		return <p title=${H.javascriptTag("window.x = 1;", [])}>Markup value</p>;
	}
}
