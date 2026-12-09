package jobs;

import haxe.Exception;
import rails.active_job.DeserializationError;
import rails.macros.JobDsl.*;

// Runtime discard probe for the generated Rails ActiveJob lane.
//
// Demonstrates: a typed Haxe job whose failure is handled by Rails
// `discard_on`, not by a RailsHx runtime wrapper.
// Type safety: `discardOn(DeserializationError)` reads the Ruby exception
// constant from a typed extern, and `performLater(recordId:Int)` is generated
// from the typed `perform` signature.
// Rails rule: `ActiveJob::DeserializationError` has no message parameter. It
// wraps the exception Ruby is rescuing. So `DeserializationError.raise()` is
// called in a `catch` (a Ruby `rescue`), and `raise(message)` is the form for
// a failure that has no exception to wrap.
// Runtime behavior: the Rails test app performs this job and asserts that
// Rails' own ActiveJob::TestHelper records it as discarded.
// Ruby output: `raise ActiveJob::DeserializationError` in a `rescue`.
@:railsJob
class DiscardProbeJob extends rails.active_job.Base {
	static final lifecycle = {
		queueAs("critical");
		discardOn(DeserializationError);
	}

	public function perform(recordId:Int):Void {
		if (recordId < 1) {
			// Nothing was thrown, so the message is the cause.
			DeserializationError.raise("discard:" + Std.string(recordId));
		}
		try {
			loadRecord(recordId);
		} catch (error:Exception) {
			// Rails wraps `error`: its message and backtrace go into the new error.
			DeserializationError.raise();
		}
	}

	function loadRecord(recordId:Int):Void {
		throw new Exception("record " + Std.string(recordId) + " is gone");
	}
}
