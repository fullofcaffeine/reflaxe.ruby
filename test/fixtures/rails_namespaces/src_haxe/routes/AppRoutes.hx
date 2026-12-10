package routes;

import controllers.admin.ReportsController as AdminReportsController;
import controllers.billing.InvoicesController as BillingInvoicesController;
import models.billing.Invoice;
import rails.macros.RoutesDsl.*;

// Haxe-owned routes for the namespaced fixture.
//
// Each namespaced controller is routed inside the matching `namespace`, as a
// Rails developer writes it. Rails resolves `to:` relative to the namespace, so
// the targets print as `reports#index` and `invoices#settle`.
@:railsRoutes
class AppRoutes {
	static final routes = {
		namespace("admin", {
			resources(resourceName("reports"), AdminReportsController, {only: [index]});
		});
		namespace("billing", {
			resources(Invoice, BillingInvoicesController, {only: [index]}, {
				member({
					patch("settle", to(BillingInvoicesController, settle), {asName: routeName("settle")});
				});
			});
		});
	};
}
