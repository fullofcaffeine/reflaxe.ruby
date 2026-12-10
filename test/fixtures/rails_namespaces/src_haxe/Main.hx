import controllers.ApplicationController;
import controllers.admin.ReportsController;
import controllers.billing.InvoicesController;
import jobs.billing.SettleInvoiceJob;
import migrations.CreateInvoices;
import models.billing.Invoice;
import routes.AppRoutes;
import test_haxe.BillingInvoicesHaxeRequestTest;
import views.InvoiceIndexView;
import views.InvoiceNewView;

// Fixture: a Rails app whose controllers, model and job are namespaced.
//
// Demonstrates: the packages below `controllers`, `models` and `jobs` become
// the Rails namespace. `controllers.admin.ReportsController` is
// `Admin::ReportsController` in `app/controllers/admin/reports_controller.rb`;
// `models.billing.Invoice` is `Billing::Invoice` in
// `app/models/billing/invoice.rb`; `jobs.billing.SettleInvoiceJob` is
// `Billing::SettleInvoiceJob` in `app/jobs/billing/settle_invoice_job.rb`.
// The app has no `admin.rb` or `billing.rb`: Zeitwerk defines `Admin` and
// `Billing` from the directories, which the compact `class Billing::Invoice`
// form needs.
// `models.billing.Invoice.railsParamKey` is `billing_invoice`, Rails'
// `param_key` for `Billing::Invoice`, so the HHX form, `requirePermit` and the
// Haxe-authored request test agree with Rails' own `form_with model:`.
// `InvoicesController.newAction` is the Rails `new` action (`@:native("new")`),
// which the compiler emits as `def new`.
// Runtime evidence: `scripts/ci/rails-namespaces.js` (run by
// `test:rails-integration`) boots this output in Rails, runs
// `zeitwerk:check`, loads each constant first in its own process, and runs the
// tests under `test/fixtures/rails_namespaces/rails/test`.
// Ruby output: only the Rails artifacts; this sentinel is not emitted.
@:rubyNoEmit
class Main {
	static function main() {
		var applicationController:ApplicationController = null;
		var reports:ReportsController = null;
		var invoices:InvoicesController = null;
		var invoice:Invoice = null;
		var job:Class<SettleInvoiceJob> = SettleInvoiceJob;
		var migration:Class<CreateInvoices> = CreateInvoices;
		var routes:Class<AppRoutes> = null;
		var indexView:Class<InvoiceIndexView> = InvoiceIndexView;
		var newView:Class<InvoiceNewView> = InvoiceNewView;
		var requestTest:Class<BillingInvoicesHaxeRequestTest> = BillingInvoicesHaxeRequestTest;
		Sys.println(applicationController == null);
		Sys.println(reports == null);
		Sys.println(invoices == null);
		Sys.println(invoice == null);
		Sys.println(job != null);
		Sys.println(migration != null);
		Sys.println(routes == null);
		Sys.println(indexView != null);
		Sys.println(newView != null);
		Sys.println(requestTest != null);
	}
}
