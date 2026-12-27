package previews.samples;

import mailers.billing.ReceiptMailer;
import rails.action_mailer.MessageDelivery;

/** The package `samples` only organizes the source: no mailer has it, so the class stays `SamplePreview`. **/
@:railsMailerPreview
class SamplePreview extends rails.action_mailer.Preview {
	public function receipt():MessageDelivery {
		return ReceiptMailer.withParams({email: "sample@example.test"}).paid();
	}
}
