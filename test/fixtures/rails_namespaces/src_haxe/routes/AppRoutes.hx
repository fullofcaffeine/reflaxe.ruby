package routes;

import controllers.admin.ReportsController as AdminReportsController;
import controllers.billing.InvoicesController as BillingInvoicesController;
import exports.ExportsController;
import models.billing.Invoice;
import rails.macros.RoutesDsl.*;

// Haxe-owned routes for the namespaced fixture.
//
// Each namespaced controller is routed inside the matching `namespace`, as a
// Rails developer writes it. Rails resolves `to:` relative to the namespace, so
// the targets print as `reports#index` and `invoices#settle`.
// `resources(Invoice, ...)` inside `namespace("billing", ...)` defines
// `billing_invoices`, the route key that Rails' polymorphic routes derive from
// `Billing::Invoice` (`form_with model:` without `url:`, `redirect_to`), so
// Rails-owned code finds the route too. The model's table is also
// `billing_invoices`; the compiler drops the namespace prefix inside the
// namespace and prints `resources :invoices`, not `billing_billing_invoices`. Its member routes use the singular
// route key: `settle_billing_invoice` and `number_billing_invoice`. Only PUT reaches
// `replaceNumber`. The `newAction` token is the Rails
// `:new` action (`new_billing_invoice`).
@:railsRoutes
class AppRoutes {
	static final routes = {
		post("exports", to(ExportsController, create));
		namespace("admin", {
			resources(resourceName("reports"), AdminReportsController, {only: [index]});
		});
		namespace("billing", {
			resources(Invoice, BillingInvoicesController, {only: [index, newAction, create]}, {
				member({
					patch("settle", to(BillingInvoicesController, settle), {asName: routeName("settle")});
					put("number", to(BillingInvoicesController, replaceNumber), {asName: routeName("number")});
				});
			});
		});
	};
}
