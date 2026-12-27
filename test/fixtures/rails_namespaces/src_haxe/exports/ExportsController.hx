package exports;

// `Reporting::ExportsController` in `app/controllers/reporting/exports_controller.rb`.
//
// The package has no `controllers` part, so `@:native` gives the Rails name. The
// route target, the file, and the job below follow from it.
@:railsController
@:native("Reporting::ExportsController")
class ExportsController extends controllers.ApplicationController {
	static final lifecycle = [];

	public function create():Void {
		ExportJob.performLater("invoices");
		render({plain: "queued"});
	}
}
