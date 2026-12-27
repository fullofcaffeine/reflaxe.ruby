package views;

import i18n.Texts;
import rails.action_view.HtmlNode;

@:railsTemplate("notes/index")
@:railsTemplateAst("render")
class IndexView {
	public static function render():HtmlNode {
		return <div>
			<p>${Texts.notes.index.title}</p>
			<p title=${Texts.notes.index.title}>Notes</p>
			<p>${"All: " + Texts.notes.statuses}</p>
		</div>;
	}
}
