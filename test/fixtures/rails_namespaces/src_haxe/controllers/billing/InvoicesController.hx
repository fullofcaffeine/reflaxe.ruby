package controllers.billing;

import jobs.billing.SettleInvoiceJob;
import models.billing.Invoice;
import rails.action_controller.Status;
import rails.action_view.Template;
import rails.macros.ParamsMacro;
import rails.macros.ViewMacro;
import routes.Routes;
import views.InvoiceIndexView;

// `Billing::InvoicesController` in `app/controllers/billing/invoices_controller.rb`.
//
// The `Billing` namespace has a directory under `app/controllers`,
// `app/models` and `app/jobs`; Zeitwerk merges them into one module.
// `index` renders `app/views/billing/invoices/index.html.erb`. `settle`
// enqueues the namespaced job, which Rails serializes by its constant name
// (`Billing::SettleInvoiceJob`).
// `create` reads `params.require("billing_invoice")`: `Invoice.railsParamKey`
// is Rails' `param_key` for `Billing::Invoice`, the key that the form of
// `InvoiceIndexView` and Rails' own `form_with model:` post.
@:railsController
class InvoicesController extends controllers.ApplicationController {
	static final lifecycle = [];

	public function index():Void {
		ViewMacro.renderTemplate(this, (Template.of(InvoiceIndexView) : Template<InvoiceIndexLocals>), {
			invoices: Invoice.order(Invoice.f.number.asc()).toArray(),
			formInvoice: Invoice.build({})
		});
	}

	public function create():Void {
		var attrs = ParamsMacro.requirePermit(params(), Invoice.railsParamKey, [Invoice.f.number]);
		var invoice = Invoice.build(attrs);
		if (!invoice.save()) {
			head(Status.unprocessableEntity);
			return;
		}
		redirectToLocation(Routes.billingInvoicesPath(), {status: Status.seeOther});
	}

	public function settle():Void {
		var invoice = Invoice.find(paramId());
		SettleInvoiceJob.performLater(invoice.id);
		redirectToLocation(Routes.billingInvoicesPath(), {status: Status.seeOther});
	}

	function paramId():Int {
		var raw = params().get("id");
		var parsed = raw == null ? null : Std.parseInt(raw);
		return parsed == null ? 0 : parsed;
	}
}
