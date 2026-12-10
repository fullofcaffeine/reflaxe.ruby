package views;

import models.billing.Invoice;
import rails.action_view.HtmlNode;
import routes.Routes;

typedef InvoiceIndexLocals = {
	var invoices:Array<Invoice>;
}

// The invoice list of `Billing::InvoicesController#index`, with a link to the
// form of the `new` action (`InvoiceNewView`), as a Rails scaffold index has.
//
// The template lives where Rails looks up the views of a namespaced
// controller, `app/views/billing/invoices/`. `Routes.newBillingInvoicePath()`
// is the typed extern of the helper that the `newAction` route defines.
// Ruby/Rails output: `link_to "New invoice", new_billing_invoice_path(), ...`.

@:railsTemplate("billing/invoices/index")
@:railsTemplateAst("render")
class InvoiceIndexView {
	public static function render(locals:InvoiceIndexLocals):HtmlNode {
		return <section class="invoices-page">
			<ul class="invoices">
				<for ${invoice in locals.invoices}>
					<li class="invoice">${invoice.number}</li>
				</for>
			</ul>
			<link_to url=${Routes.newBillingInvoicePath()} text="New invoice" class="new-invoice" />
		</section>;
	}
}
