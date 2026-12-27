package test_haxe;

import models.billing.Invoice;
import rails.action_controller.Status;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Fixtures.*;
import rails.test.Request.*;
import rails.test.RequestParams;
import rails.test.RequestTestCase;
import routes.Routes;

// Haxe-authored request test for the namespaced model.
//
// `RequestParams.model(Invoice.railsParamKey, ...)` posts under the model's own
// key, `billing_invoice`, which `InvoicesController.create` reads. The
// generated Ruby is `params: {"billing_invoice" => {number: "HX-1"}}`.
// `fixture(Invoice, "open")` reads `rails/test/fixtures/billing/invoices.yml`.
// `Routes.newBillingInvoicePath()` reaches the `new` action, which the Haxe
// method `newAction` becomes through `@:native("new")`.
@:railsTest("controllers/billing_invoices_haxe_request_test")
class BillingInvoicesHaxeRequestTest extends RequestTestCase {
	@:railsTests
	static function define():Void {
		test("the new action serves the form for the namespaced param key", () -> {
			get(Routes.newBillingInvoicePath());
			assertResponse(Status.ok);
			includes(responseBody(), "billing_invoice[number]");
		});
		test("typed request params post under the namespaced param key", () -> {
			assertDifference(() -> Invoice.count(), 1, () -> {
				post(Routes.billingInvoicesPath(), {params: RequestParams.model(Invoice.railsParamKey, {number: "HX-1"})});
			});
			assertResponse(Status.seeOther);
			assertRedirectedTo(Routes.billingInvoicesPath());
			equal(["C-3", "HX-1"], Invoice.order(Invoice.f.number.asc()).pluck(Invoice.f.number));
		});
		// Only PUT has this route. Rails sends a form when it does not find the
		// `as` encoder, so the media type proves that Rails parsed a JSON body.
		test("put sends the params as JSON", () -> {
			var invoice = fixture(Invoice, "open");
			equal("C-3", invoice.number);
			put(Routes.numberBillingInvoicePath(invoice), {params: params(Invoice, {number: "J-1"}), as: "json"});
			assertResponse(Status.ok);
			equal("application/json", responseBody());
			equal("J-1", Invoice.find(invoice.id).number);
		});
		// Rails runs the index action for HEAD and sends no body.
		test("head gets the headers of the page without its body", () -> {
			get(Routes.billingInvoicesPath());
			includes(responseBody(), "C-3");
			head(Routes.billingInvoicesPath());
			assertResponse(Status.ok);
			equal("text/html", responseMediaType());
			equal("", responseBody());
		});
	}
}
