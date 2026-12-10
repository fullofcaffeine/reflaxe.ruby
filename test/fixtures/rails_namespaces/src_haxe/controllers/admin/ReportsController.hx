package controllers.admin;

import models.billing.Invoice;

// `Admin::ReportsController` in `app/controllers/admin/reports_controller.rb`.
//
// `Admin` exists only as the `app/controllers/admin` directory, so only
// Zeitwerk can define it. The action reads a model from another namespace
// (`Billing::Invoice`).
@:railsController
class ReportsController extends controllers.ApplicationController {
	static final lifecycle = [];

	public function index():Void {
		var settled = Invoice.where({settled: true}).order(Invoice.f.number.asc()).pluck(Invoice.f.number);
		render({plain: "Settled: " + settled.join(", ")});
	}
}
