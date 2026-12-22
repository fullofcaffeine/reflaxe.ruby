package mailers;

import rails.action_view.Template;
import rails.macros.MailerMacro;
import views.TallyReceiptView;

// Fixture: the instance variables of a mailer (haxe_ruby-fj0j.43).
//
// ActionMailer sends mail through a call on the mailer class
// (`TallyMailer.receipt(...)`), which runs any name in `action_methods`. The
// private variable `productName` is declared below the Ruby `private` line, so
// the mail actions are only `receipt`, and the mail action still sets and
// reads it on `self`.
@:railsMailer
class TallyMailer extends rails.action_mailer.Base {
	var productName:String;

	public function receipt(email:String):Void {
		productName = "RailsHx";
		MailerMacro.mailHtml(this, {
			to: email,
			from: "team@example.test",
			subject: productName + " receipt"
		}, Template.of(TallyReceiptView), {productName: productName});
	}
}
