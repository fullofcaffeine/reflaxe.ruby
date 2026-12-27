package views;

import models.Document;
import rails.action_view.HtmlNode;

@:railsTemplate("documents/show")
class DocumentView {
	public static function render(document:Document, ?note:String):HtmlNode {
		return <article>
			<h1>${document.title}</h1>
			<if ${note != null}><p>${note}</p></if>
		</article>;
	}
}
