package routes;

import models.billing.Invoice;

// Typed externs for the route helpers that `AppRoutes` makes Rails define.
//
// An app generates this file from `bin/rails routes` (`hxruby:routes`); the
// fixture keeps it by hand, and its Rails tests call each helper.
@:native("self")
extern class Routes {
	@:native("admin_reports_path")
	public static function adminReportsPath():String;

	@:native("billing_invoices_path")
	public static function billingInvoicesPath():String;

	@:native("new_billing_invoice_path")
	public static function newBillingInvoicePath():String;

	@:native("number_billing_invoice_path")
	public static function numberBillingInvoicePath(invoice:Invoice):String;
}
