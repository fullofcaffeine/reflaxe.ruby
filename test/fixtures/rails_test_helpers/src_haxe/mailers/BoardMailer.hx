package mailers;

import rails.action_mailer.MessageDelivery;
import rails.macros.MailerDsl.*;
import views.CreatedTextView;

typedef BoardMailerParams = {
	var title:String;
}

@:railsMailer
@:railsMailerParams(BoardMailerParams)
class BoardMailer extends rails.action_mailer.Base {
	public function created():MessageDelivery {
		return mailViews({from: "boards@example.test", to: "ada@example.test", subject: param(p.title)}, {text: CreatedTextView}, {title: param(p.title)});
	}
}
