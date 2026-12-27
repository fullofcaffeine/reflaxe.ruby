package mailers;

import rails.action_mailer.MailLayout;
import rails.action_mailer.MessageDelivery;
import rails.action_view.Template;
import rails.macros.MailerMacro;
import views.NoteTextView;

typedef NoteMailerParams = {
	var subject:String;
}

@:railsMailer
@:railsMailerParams(NoteMailerParams)
class NoteMailer extends rails.action_mailer.Base {
	public function note():MessageDelivery {
		var subject = param(NoteMailer.p.subject);
		return MailerMacro.mailText(this, {
			to: "team@example.test",
			from: "team@example.test",
			subject: subject,
			layout: MailLayout.none()
		}, Template.of(NoteTextView), {title: subject});
	}
}
