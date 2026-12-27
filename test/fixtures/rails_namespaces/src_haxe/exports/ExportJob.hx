package exports;

// `Reporting::ExportJob` in `app/jobs/reporting/export_job.rb`.
@:railsJob
@:native("Reporting::ExportJob")
class ExportJob extends ApplicationJob {
	public function perform(name:String):String {
		return report(name);
	}
}
