package views.note_mailer;

import i18n.Texts;
import rails.action_view.HtmlNode;

typedef CreatedLocals = {
	var name:String;
}

@:railsTemplate("note_mailer/created.html.erb")
@:railsTemplateAst("render")
class CreatedHtmlView {
	public static function render(locals:CreatedLocals):HtmlNode {
		return <p>${Texts.noteMailer.created.bodyHtml({name: locals.name})}</p>;
	}
}
