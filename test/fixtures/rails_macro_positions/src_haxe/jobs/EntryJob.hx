package jobs;

import rails.macros.JobDsl.*;
import ruby.StandardError;

@:railsJob
class EntryJob extends rails.active_job.Base {
	static final lifecycle = {
		queueAs("mailers");
		retryOn(StandardError, {waitSeconds: 5, attempts: 3});
		discardOnNamed("ActiveJob::DeserializationError");
	};

	public function perform(id:Int):Void {}
}
