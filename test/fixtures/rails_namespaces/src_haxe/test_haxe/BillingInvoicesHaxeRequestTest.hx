package test_haxe;

import models.billing.Invoice;
import rails.action_controller.Status;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestParams;
import rails.test.RequestTestCase;
import routes.Routes;

// Haxe-authored request test for the namespaced model.
//
// `RequestParams.model(Invoice.railsParamKey, ...)` posts under the model's own
// key, `billing_invoice`, which `InvoicesController.create` reads. The
// generated Ruby is `params: {"billing_invoice" => {number: "HX-1"}}`.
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
			equal(["HX-1"], Invoice.order(Invoice.f.number.asc()).pluck(Invoice.f.number));
		});
	}
}
