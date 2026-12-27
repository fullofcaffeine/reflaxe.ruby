package rails.test;

/**
	Typed test helpers for Active Job.

	Using one of these helpers in an `@:railsTest` body asks the compiler to
	include Rails' own `ActiveJob::TestHelper` in the generated test. The
	compiler lowers the call to the block form of the Rails helper; no RailsHx
	runtime is emitted. Rails swaps in its test queue for these tests, so a job
	runs only inside `performEnqueuedJobs`. An RSpec file has
	`expect { ... }.to have_enqueued_job(Job).once` for `assertEnqueuedJobs`.
**/
class ActiveJobAssert {
	/** `assert_enqueued_jobs(count, only: job) { ... }`: `body` enqueues `job` exactly `count` times. **/
	@:railsTestInclude("ActiveJob::TestHelper")
	public static function assertEnqueuedJobs(count:Int, job:Class<rails.active_job.Base>, body:Void->Void):Void {
		throw "rails.test.ActiveJobAssert.assertEnqueuedJobs must be lowered by reflaxe.ruby.";
	}

	/** `perform_enqueued_jobs { ... }`: runs each job that `body` enqueues, with its arguments serialized as in production. **/
	@:railsTestInclude("ActiveJob::TestHelper")
	public static function performEnqueuedJobs(body:Void->Void):Void {
		throw "rails.test.ActiveJobAssert.performEnqueuedJobs must be lowered by reflaxe.ruby.";
	}
}
