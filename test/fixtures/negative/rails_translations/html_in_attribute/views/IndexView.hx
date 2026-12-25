package views;

import i18n.Texts;
import rails.action_view.HtmlNode;

@:railsTemplate("notes/index")
@:railsTemplateAst("render")
class IndexView {
	public static function render():HtmlNode {
		return <p title=${Texts.notes.index.introHtml({name: "Ada"})}>Notes</p>;
	}
}
