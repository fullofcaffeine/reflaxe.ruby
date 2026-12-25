package mailers;

import i18n.Texts;
import rails.action_mailer.MessageDelivery;
import rails.macros.MailerDsl.*;
import views.note_mailer.CreatedHtmlView;
import views.note_mailer.CreatedTextView;

typedef NoteMailerParams = {
	var name:String;
}

@:railsMailer
@:railsMailerParams(NoteMailerParams)
class NoteMailer extends rails.action_mailer.Base {
	public function created():MessageDelivery {
		var name = param(p.name);
		return mailViews({to: "a@example.test", from: "b@example.test", subject: Texts.noteMailer.created.subject({name: name})},
			{html: CreatedHtmlView, text: CreatedTextView}, {name: name});
	}
}
