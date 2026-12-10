import jobs.SendWelcomeEmailJob;
import jobs.DiscardProbeJob;
import jobs.RetryProbeJob;

// Rails example: ActiveJob with typed enqueue calls.
//
// Demonstrates: each `@:railsJob` class gets `performLater` and `performNow`
// with the same argument types as its `perform` method.
// Mistake prevented: an enqueue call whose arguments do not match `perform`.
// In plain Rails (general knowledge): `perform_later` accepts the arguments
// and enqueues the job. A wrong count or type fails later, in the worker.
// Try it: change `performLater(42, ...)` to `performLater("42", ...)`
// -> String should be Int
// Negative fixtures: `scripts/ci/active-job-smoke.js` (`invalid`,
// `invalidReturn`, `invalidLifecycle`, `nonBlockLifecycle`).
// Rails output: `app/jobs/*.rb` with `queue_as`, `retry_on`, `discard_on`.
class Main {
	static function main() {
		SendWelcomeEmailJob.performLater(42, "reader@example.test");
		SendWelcomeEmailJob.performNow(7, "now@example.test");
		RetryProbeJob.performLater(1);
		DiscardProbeJob.performLater(9);
	}
}
