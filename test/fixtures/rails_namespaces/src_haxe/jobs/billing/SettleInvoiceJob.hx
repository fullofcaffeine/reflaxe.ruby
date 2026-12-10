package jobs.billing;

import models.billing.Invoice;
import rails.active_record.RecordNotFound;
import rails.macros.JobDsl.*;

// `Billing::SettleInvoiceJob` in `app/jobs/billing/settle_invoice_job.rb`.
//
// ActiveJob stores the job class by its constant name, and the worker finds it
// again through Zeitwerk, so the namespaced constant must load on its own.
@:railsJob
class SettleInvoiceJob extends rails.active_job.Base {
	static final lifecycle = {
		queueAs("billing");
		// An invoice deleted before the job runs leaves nothing to settle.
		discardOn(RecordNotFound);
	}

	public function perform(invoiceId:Int):Void {
		Invoice.find(invoiceId).update({settled: true});
	}
}
