package previews.billing;

import mailers.billing.ReceiptMailer;
import rails.action_mailer.MessageDelivery;

/** `Billing::ReceiptMailerPreview`, because `mailers.billing.ReceiptMailer` exists. **/
@:railsMailerPreview
class ReceiptMailerPreview extends rails.action_mailer.Preview {
	public function paid():MessageDelivery {
		return ReceiptMailer.withParams({email: "customer@example.test"}).paid();
	}
}
