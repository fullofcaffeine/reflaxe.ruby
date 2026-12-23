package mailers;

import rails.action_mailer.MessageDelivery;
import rails.action_view.Template;
import rails.macros.MailerDsl.*;
import rails.macros.MailerMacro;
import views.EntryView;

typedef EntryMailerParams = {
	var email:String;
}

@:railsMailer
@:railsMailerParams(EntryMailerParams)
class EntryMailer extends rails.action_mailer.Base {
	static final lifecycle = {
		defaults({from: "team@example.test"});
		beforeAction(prepare, {only: [created]});
	};

	public function created(email:String):MessageDelivery {
		return MailerMacro.mailHtml(this, {to: email, subject: "New"}, Template.of(EntryView), {name: email});
	}

	function prepare():Void {}
}
