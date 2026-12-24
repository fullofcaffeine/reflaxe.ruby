package mailers;

import models.User;
import rails.action_mailer.MessageDelivery;
import rails.macros.MailerDsl.*;
import views.WelcomeEmailHtmlView;
import views.WelcomeEmailTextView;

typedef UserMailerParams = {
	var user:User;
}

// Try it: delete `roleLabel:`. Haxe stops with "mailViews html locals do not
// match the Template<TLocals> contract. Missing: roleLabel". Rails raises when
// the background job renders the mail.

@:railsMailer
@:railsMailerParams(UserMailerParams)
class UserMailer extends rails.action_mailer.Base {
	static final lifecycle = {
		defaults({from: "railshx@example.test"});
	};

	public function welcome():MessageDelivery {
		var user = param(p.user);
		return mailViews({to: user.email, subject: "Welcome to RailsHx Todo"}, {html: WelcomeEmailHtmlView, text: WelcomeEmailTextView},
			{name: user.name, roleLabel: user.roleLabel()});
	}
}
