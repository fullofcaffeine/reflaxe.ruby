package mailers.billing;

import rails.action_mailer.MailLayout;
import rails.action_mailer.MessageDelivery;
import rails.macros.MailerDsl.*;

typedef ReceiptParams = {
	var email:String;
}

/**
	`mail` names no template, so Rails looks for `billing/receipt_mailer/paid`:
	the namespace of the mailer decides the directory.
**/
@:railsMailer
@:railsMailerParams(ReceiptParams)
class ReceiptMailer extends rails.action_mailer.Base {
	public function paid():MessageDelivery {
		return mail({
			to: param(p.email),
			from: "billing@example.test",
			subject: "Paid",
			layout: MailLayout.none()
		});
	}
}
