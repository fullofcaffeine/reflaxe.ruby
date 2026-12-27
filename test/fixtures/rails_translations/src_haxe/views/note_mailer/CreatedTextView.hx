package views.note_mailer;

import i18n.Texts;
import rails.action_view.HtmlNode;
import views.note_mailer.CreatedHtmlView.CreatedLocals;

@:railsTemplate("note_mailer/created.text.erb")
@:railsTemplateAst("render")
class CreatedTextView {
	public static function render(locals:CreatedLocals):HtmlNode {
		return <>${Texts.noteMailer.created.subject({name: locals.name})}</>;
	}
}
