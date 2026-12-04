package views;

import rails.action_view.HtmlNode;

// The template of the negative fixture `InvalidTemplateValueMain`.
@:railsTemplate("inventory/_erased")
@:railsTemplateAst("render")
class ErasedTemplateView {
	public static function render():HtmlNode {
		return <section id="erased">Erased</section>;
	}
}
