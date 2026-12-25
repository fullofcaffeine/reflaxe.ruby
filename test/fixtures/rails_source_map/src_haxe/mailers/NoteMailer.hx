package mailers;

import models.Note;
import rails.action_mailer.MessageDelivery;
import rails.macros.MailerDsl.*;
import views.NoteTextView;

typedef NoteMailerParams = {
	var note:Note;
}

@:railsMailer
@:railsMailerParams(NoteMailerParams)
class NoteMailer extends rails.action_mailer.Base {
	public function created():MessageDelivery {
		return mailViews({from: "notes@example.test", to: "ada@example.test", subject: "A note"}, {text: NoteTextView}, {note: param(p.note)}); // at:mailer
	}
}
