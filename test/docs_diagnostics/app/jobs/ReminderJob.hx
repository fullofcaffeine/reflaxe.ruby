package jobs;

import rails.macros.JobDsl.*;

@:railsJob
class ReminderJob extends rails.active_job.Base {
	static final lifecycle = {
		queueAs("mailers");
	}

	public function perform(todoId:Int):Void {}
}
