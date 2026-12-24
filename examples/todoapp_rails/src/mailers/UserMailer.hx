package mailers;

import models.User;
import rails.action_mailer.MessageDelivery;
import rails.action_view.Template;
import rails.macros.MailerDsl.*;
import rails.macros.MailerMacro;
import views.WelcomeEmailHtmlView;
import views.WelcomeEmailTextView;

typedef UserMailerParams = {
	var user:User;
}

// Try it: delete `roleLabel:`. Haxe stops with "html locals do not match the
// Template<TLocals> contract. Missing: roleLabel". Rails raises when the
// background job renders the mail.

@:railsMailer
@:railsMailerParams(UserMailerParams)
class UserMailer extends rails.action_mailer.Base {
	static final lifecycle = {
		defaults({from: "railshx@example.test"});
	};

	public function welcome():MessageDelivery {
		var user = param(UserMailer.p.user);
		var locals = {name: user.name, roleLabel: user.roleLabel()};
		return MailerMacro.mailMultipart(this, {
			to: user.email,
			subject: "Welcome to RailsHx Todo"
		}, Template.of(WelcomeEmailHtmlView), locals,
			Template.of(WelcomeEmailTextView), locals);
	}
}
