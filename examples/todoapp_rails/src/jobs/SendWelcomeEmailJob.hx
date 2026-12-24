package jobs;

import mailers.UserMailer;
import models.User;
import rails.active_job.DeserializationError;
import rails.macros.JobDsl.*;

@:railsJob
class SendWelcomeEmailJob extends rails.active_job.Base {
	static final lifecycle = {
		queueAs("mailers");
		// The user can be deleted before the job runs.
		discardOn(DeserializationError);
	}

	public function perform(user:User):Void {
		UserMailer.withParams({user: user}).welcome().deliverNow();
	}
}
