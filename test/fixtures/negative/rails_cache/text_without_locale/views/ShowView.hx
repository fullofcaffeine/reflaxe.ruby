package views;

import i18n.Texts;
import rails.I18n;
import rails.action_view.HtmlNode;

@:railsTemplate("notes/show")
class ShowView {
	public static function render():HtmlNode {
		return <>
			<cache key=${["title", I18n.locale]}>${Texts.notes.index.title()}</cache>
			<cache key="title"><h1>${Texts.notes.index.title()}</h1></cache>
		</>;
	}
}
