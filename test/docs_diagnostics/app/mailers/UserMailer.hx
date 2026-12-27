package mailers;

import rails.action_view.Template;
import rails.macros.MailerDsl.*;
import views.WelcomeView;

@:railsMailer
class UserMailer extends rails.action_mailer.Base {
	static final lifecycle = {
		defaults({from: "team@example.test", replyTo: "reply@example.test"});
		beforeAction(prepare, {only: [welcome]});
	};

	public function welcome(email:String):rails.action_mailer.MessageDelivery {
		return mail({to: email, subject: "Welcome"});
	}

	function prepare():Void {}
}
