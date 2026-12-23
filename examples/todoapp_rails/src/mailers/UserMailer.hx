package mailers;

import models.User;
import rails.action_mailer.MessageDelivery;
import rails.action_view.Template;
import rails.macros.MailerDsl.*;
import rails.macros.MailerMacro;
import views.WelcomeEmailHtmlView;
import views.WelcomeEmailHtmlView.WelcomeEmailLocals;
import views.WelcomeEmailTextView;

typedef UserMailerParams = {
	var user:User;
}

// Typed Action Mailer class.
//
// Demonstrates: a parameterized mail with an HTML part and a text part.
// Type safety: `withParams({user: ...})` requires the params of
// `UserMailerParams`, and both templates check the same `WelcomeEmailLocals`.
// Try it: delete `roleLabel:` below and recompile. Haxe fails with "Object
// requires field roleLabel". In plain Rails the template raises when the
// background job renders the mail.
// IntelliSense: editors should complete `UserMailer.p.user` and the locals.
// Ruby/Rails output: `app/mailers/user_mailer.rb`, called as
// `UserMailer.with(user: user).welcome`.

@:railsMailer
@:railsMailerParams(UserMailerParams)
class UserMailer extends rails.action_mailer.Base {
	static final lifecycle = {
		defaults({from: "railshx@example.test"});
	};

	public function welcome():MessageDelivery {
		var user = param(UserMailer.p.user);
		var locals:WelcomeEmailLocals = {name: user.name, roleLabel: user.roleLabel()};
		return MailerMacro.mailMultipart(this, {
			to: user.email,
			subject: "Welcome to RailsHx Todo"
		}, Template.of(WelcomeEmailHtmlView), locals,
			Template.of(WelcomeEmailTextView), locals);
	}
}
