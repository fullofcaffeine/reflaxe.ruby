package jobs;

import mailers.UserMailer;
import models.User;
import rails.active_job.DeserializationError;
import rails.macros.JobDsl.*;

// Sends the welcome mail in the background.
//
// Demonstrates: a job that takes a record. Rails stores a GlobalID in the
// queue (`gid://.../User/7`) and loads the user again when the job runs, so
// the job never works with stale column values.
// Type safety: `performLater` has the argument types of `perform`, so
// `SendWelcomeEmailJob.performLater(todo)` does not compile. In plain Rails
// the wrong record is queued and the job fails later, in the worker.
// IntelliSense: editors should complete `performLater(user:User)`.
// Ruby/Rails output: `class SendWelcomeEmailJob < ActiveJob::Base` with
// `queue_as` and `discard_on`.
@:railsJob
class SendWelcomeEmailJob extends rails.active_job.Base {
	static final lifecycle = {
		queueAs("mailers");
		// The user can be deleted before the job runs. Rails then cannot load
		// the record, and there is nobody left to welcome.
		discardOn(DeserializationError);
	}

	public function perform(user:User):Void {
		UserMailer.withParams({user: user}).welcome().deliverNow();
	}
}
