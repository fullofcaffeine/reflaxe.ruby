package views;

import models.Note;
import rails.action_view.HtmlNode;

@:railsTemplate("note_mailer/created.text.erb")
@:railsTemplateAst("render")
class NoteTextView {
	public static function render(note:Note):HtmlNode {
		// at:mail_view:+3
		return <>
			New note:
			${note.broken()}
		</>;
	}
}
