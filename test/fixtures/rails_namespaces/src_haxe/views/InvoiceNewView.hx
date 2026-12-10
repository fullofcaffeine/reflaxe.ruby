package views;

import models.billing.Invoice;
import rails.action_view.HtmlNode;
import routes.Routes;

typedef InvoiceNewLocals = {
	// The blank record behind the "new invoice" form.
	var formInvoice:Invoice;
}

// The form of `Billing::InvoicesController#new`, the action that the Haxe
// method `newAction` becomes through `@:native("new")`.
//
// Rails renders it from `app/views/billing/invoices/new.html.erb`.
// `Invoice.railsParamKey` is Rails' `param_key` for `Billing::Invoice`,
// `billing_invoice`, so the fields post as `billing_invoice[number]`: what
// Rails' own `form_with model: invoice` posts, and what
// `InvoicesController.create` reads.
// Ruby/Rails output: `form_with model: form_invoice, url:
// billing_invoices_path(), scope: :billing_invoice`.

@:railsTemplate("billing/invoices/new")
@:railsTemplateAst("render")
class InvoiceNewView {
	public static function render(locals:InvoiceNewLocals):HtmlNode {
		return <section class="invoice-form-page">
			<form_with model=${locals.formInvoice} url=${Routes.billingInvoicesPath()} scope=${Invoice.railsParamKey}>
				<field_label name=${Invoice.f.number}>Number</field_label>
				<text_field name=${Invoice.f.number} />
				<submit type="submit">Create invoice</submit>
			</form_with>
		</section>;
	}
}
