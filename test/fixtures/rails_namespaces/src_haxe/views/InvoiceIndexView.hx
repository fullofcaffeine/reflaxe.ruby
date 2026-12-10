package views;

import models.billing.Invoice;
import rails.action_view.HtmlNode;

typedef InvoiceIndexLocals = {
	var invoices:Array<Invoice>;
}

// The invoice list of `Billing::InvoicesController#index`.
//
// The template lives where Rails looks up the views of a namespaced
// controller, `app/views/billing/invoices/`.

@:railsTemplate("billing/invoices/index")
@:railsTemplateAst("render")
class InvoiceIndexView {
	public static function render(locals:InvoiceIndexLocals):HtmlNode {
		return <ul class="invoices">
			<for ${invoice in locals.invoices}>
				<li class="invoice">${invoice.number}</li>
			</for>
		</ul>;
	}
}
