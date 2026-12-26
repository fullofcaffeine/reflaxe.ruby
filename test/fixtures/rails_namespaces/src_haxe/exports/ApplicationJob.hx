package exports;

// `Reporting::ApplicationJob`: what the export jobs share. It has no
// `@:railsJob` and no `perform`, because Rails does not run it. It is still an
// ActiveJob class in `app/jobs/reporting/application_job.rb`.
@:native("Reporting::ApplicationJob")
class ApplicationJob extends rails.active_job.Base {
	function report(name:String):String {
		return "exported " + name;
	}
}
