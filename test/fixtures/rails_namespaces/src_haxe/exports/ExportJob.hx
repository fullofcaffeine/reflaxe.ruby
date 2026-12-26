package exports;

// `Reporting::ExportJob` in `app/jobs/reporting/export_job.rb`.
@:railsJob
@:native("Reporting::ExportJob")
class ExportJob extends rails.active_job.Base {
	public function perform(name:String):Void {}
}
