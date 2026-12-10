package views;

import models.billing.Invoice;
import rails.action_view.HtmlNode;
import routes.Routes;

typedef InvoiceIndexLocals = {
	var invoices:Array<Invoice>;
	// The blank record behind the "new invoice" form.
	var formInvoice:Invoice;
}

// The invoice list of `Billing::InvoicesController#index`, with a form for a
// new invoice.
//
// The template lives where Rails looks up the views of a namespaced
// controller, `app/views/billing/invoices/`.
// `Invoice.railsParamKey` is Rails' `param_key` for `Billing::Invoice`,
// `billing_invoice`, so the fields post as `billing_invoice[number]`: what
// Rails' own `form_with model: invoice` posts, and what
// `InvoicesController.create` reads.
// Ruby/Rails output: `form_with model: form_invoice, url:
// billing_invoices_path(), scope: :billing_invoice`.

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
			<form_with model=${locals.formInvoice} url=${Routes.billingInvoicesPath()} scope=${Invoice.railsParamKey}>
				<field_label name=${Invoice.f.number}>Number</field_label>
				<text_field name=${Invoice.f.number} />
				<submit type="submit">Create invoice</submit>
			</form_with>
		</section>;
	}
}
