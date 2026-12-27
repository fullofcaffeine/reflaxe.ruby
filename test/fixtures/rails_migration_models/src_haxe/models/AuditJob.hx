package models;

import rails.macros.JobDsl.*;

@:railsJob
class AuditJob extends rails.active_job.Base {
	static final lifecycle = [queueAs("audits")];

	public function perform(id:Int):Void {}
}
