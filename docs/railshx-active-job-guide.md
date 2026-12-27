# RailsHx ActiveJob Guide

RailsHx jobs are Haxe-authored Rails jobs. The compiler emits ordinary
`ActiveJob::Base` subclasses; typed Haxe methods and contextual lifecycle
declarations are the authoring layer, not a parallel job runtime.

## Job Classes

Annotate a Haxe class with `@:railsJob` and extend `rails.active_job.Base`:

```haxe
import rails.active_job.DeserializationError;
import rails.macros.JobDsl.*;
import ruby.StandardError;

@:railsJob
class SendWelcomeEmailJob extends rails.active_job.Base {
	static final lifecycle = {
		queueAs("mailers");
		retryOn(StandardError, {waitSeconds: 5, attempts: 3});
		discardOn(DeserializationError);
	}

	public function perform(userId:Int, email:String):Void {
		trace("welcome:" + email);
	}
}
```

`lifecycle` is a contextual RailsHx block. The calls are valid Haxe expressions,
validated by `rails.macros.JobDsl`, and erased by the Ruby compiler into Rails
class macros. Prefer typed exception refs such as `StandardError` and
`DeserializationError`; use `retryOnNamed("Ruby::Constant")` or
`discardOnNamed("Ruby::Constant")` only for external exceptions that do not have
a typed extern yet. Legacy `@:queueAs`, `@:retryOn`, and `@:discardOn` metadata
still compiles for compatibility, but new RailsHx jobs should use `lifecycle`.

Generated Ruby stays Rails-shaped:

```ruby
class SendWelcomeEmailJob < ActiveJob::Base
  queue_as :mailers
  retry_on StandardError, wait: 5.seconds, attempts: 3
  discard_on ActiveJob::DeserializationError

  def perform(user_id, email)
    # normal generated Ruby body
  end
end
```

### A Parent That Jobs Share

Put what your jobs share in a class without `@:railsJob`:

```haxe
class ApplicationJob extends rails.active_job.Base {
	function report(name:String):Void {}
}

@:railsJob
class ExportJob extends ApplicationJob {
	public function perform(name:String):Void {
		report(name);
	}
}
```

Ruby gets `class ExportJob < ApplicationJob` and
`class ApplicationJob < ActiveJob::Base`. The parent needs no `perform`. The
same works for a mailer, and for a channel, whose parent needs no `subscribed`.

## Typed Enqueue Helpers

`rails.macros.JobMacro` derives static enqueue helpers from the `perform`
signature:

```haxe
SendWelcomeEmailJob.performLater(42, "reader@example.test");
SendWelcomeEmailJob.performNow(7, "now@example.test");
```

Those calls type-check in Haxe and lower to Rails:

```ruby
Jobs::SendWelcomeEmailJob.perform_later(42, "reader@example.test")
Jobs::SendWelcomeEmailJob.perform_now(7, "now@example.test")
```

If `perform` expects `(userId:Int, email:String)`, then
`performLater("not-an-int", 42)` fails during Haxe compilation.
`performNow(...)` preserves the declared return type of `perform(...)`, so a
job whose `perform` returns `String` can be assigned to `String` and will fail
if assigned to `Int`. `performLater(...)` returns a typed
`rails.active_job.Base` enqueue handle instead of `Dynamic`.

The generated Rails runtime lane also checks ActiveJob serialization for typed
perform arguments. A generated job instance serializes `(42,
"reader@example.test")` into Rails' normal `"arguments"` payload and
`ActiveJob::Base.deserialize(...)` restores the same generated job class and
typed argument values.

## Retry And Discard Runtime Coverage

Lifecycle declarations lower to Rails' own retry/discard class macros. The
canonical runtime fixture includes a `RetryProbeJob` that raises a generated
`HxValueException` (a subclass of `HxException`) from typed Haxe code:

```haxe
@:railsJob
class RetryProbeJob extends rails.active_job.Base {
	static final lifecycle = {
		queueAs("critical");
		retryOn(StandardError, {waitSeconds: 5, attempts: 2, queue: "retries"});
	}

	public function perform(attempt:Int):Void {
		throw "retry:" + Std.string(attempt);
	}
}
```

Because `HxException` is a Ruby `StandardError`, Rails' `retry_on
StandardError` handles it normally. The generated Rails test performs the job
through `ActiveJob::TestHelper` and asserts that the failed work is re-enqueued
on the typed retry queue.

The same runtime lane includes a discard probe:

```haxe
@:railsJob
class DiscardProbeJob extends rails.active_job.Base {
	static final lifecycle = {
		queueAs("critical");
		discardOn(DeserializationError);
	}

	public function perform(recordId:Int):Void {
		try {
			loadRecord(recordId);
		} catch (error:Exception) {
			DeserializationError.raise();
		}
	}
}
```

`DeserializationError.raise()` is a typed RailsHx facade for Rails' own discard
path, so apps do not need app-level `__ruby__`. It follows the Rails rule for
this error: `ActiveJob::DeserializationError` has no message parameter and
wraps the exception that Ruby is rescuing.

- In a `catch`, call `DeserializationError.raise()`. The Ruby output is
  `raise ActiveJob::DeserializationError` in the `rescue`, and Rails wraps the
  caught exception. Outside a `catch` there is no exception to wrap, and Rails
  fails with a `NoMethodError`.
- When nothing was thrown, call `DeserializationError.raise(message)`. The Ruby
  output raises the message first and raises the Rails error from a `rescue`:

```ruby
begin
  raise ("discard:" + HXRuby.stringify(record_id))
rescue StandardError
  raise ActiveJob::DeserializationError
end
```

Earlier releases emitted `ActiveJob::DeserializationError.new(message)` for
`raise(message)`, which Rails rejects with an `ArgumentError`. Existing calls
compile unchanged and now reach `discard_on`.

The generated Rails test uses `ActiveJob::TestHelper` and asserts that the job
is recorded as discarded by Rails' test adapter, and that the error carries the
cause.

## Pass A Record

`perform` can take a model. Rails stores a GlobalID in the queue, not the
column values, and loads the record again when the job runs:

<!-- snippet: fragment -->
```haxe
public function perform(user:User):Void {
	UserMailer.withParams({user: user}).welcome().deliverNow();
}
```

`performLater` takes the same type, so `performLater(todo)` does not compile.
If the record is deleted first, Rails raises `ActiveJob::DeserializationError`.
Declare `discardOn(DeserializationError)` when the job has no more work then.

Enqueue the job after the transaction commits. Otherwise a worker can run
before the row is visible, or after a rollback. A model callback does this:

<!-- snippet: fragment -->
```haxe
@:railsCallback("after_create_commit")
function sendWelcomeEmail():Void {
	SendWelcomeEmailJob.performLater(this);
}
```

## Test Jobs In Haxe

`rails.test.ActiveJobAssert` has the block helpers of Rails'
`ActiveJob::TestHelper`. The generated test includes that module:

<!-- snippet: fragment -->
```haxe
assertEnqueuedJobs(1, SendWelcomeEmailJob, () -> createUser("Ada"));
performEnqueuedJobs(() -> createUser("Grace"));
```

```ruby
assert_enqueued_jobs(1, only: SendWelcomeEmailJob) { self.create_user("Ada") }
perform_enqueued_jobs { self.create_user("Grace") }
```

A spec gets the matcher of rspec-rails:

```ruby
expect { self.create_user("Ada") }.to have_enqueued_job(SendWelcomeEmailJob).once
```

## Runtime Strategy

`npm run test:active-job` is the fast compiler/static lane. It checks:

- `@:railsJob` emits an `ActiveJob::Base` subclass.
- `lifecycle` queue/retry/discard declarations lower to Rails class macros.
- `perform(...)` args lower to Ruby method args.
- generated `performLater`/`performNow` calls lower to Rails enqueue APIs.
- bad enqueue args fail during Haxe compilation.
- `performNow(...)` preserves the `perform(...)` return type and rejects wrong
  assignments during Haxe compilation.
- unsafe named exception constants fail during Haxe compilation.
- generated Rails serialization/deserialization preserves the generated job
  class and typed perform arguments.
- generated Rails retry behavior re-enqueues a failed typed Haxe job on the
  configured retry queue.
- generated Rails discard behavior records a failed typed Haxe job through
  Rails' test adapter.
- when Rails gems are available, a generated Rails app uses
  `ActiveJob::TestHelper` to assert queue name, enqueue behavior,
  serialization/deserialization, retry behavior, discard behavior, and
  `perform_enqueued_jobs` execution.

Local `npm run test:active-job` skips the runtime Rails pass if the generated
app bundle is unavailable. `npm run test:rails-runtime` includes
`REQUIRE_RAILS=1 npm run test:active-job`, installs the generated app bundle
when needed, and makes missing Rails runtime dependencies fail instead of
silently skipping.

## Production Support Notes

The supported production path is Rails-native ActiveJob output plus typed Haxe
authoring. RailsHx does not wrap adapters; generated jobs use whichever
`config.active_job.queue_adapter` the Rails app configures.

Current runtime coverage uses Rails' test adapter because it is deterministic
and available in a generated app. It proves Rails consumes the generated
`queue_as`, `retry_on`, and `discard_on` artifacts correctly. Adapter-specific
behavior for Sidekiq, Solid Queue, Delayed Job, GoodJob, or custom adapters is
intentionally app-owned unless a future RailsHx API needs adapter-aware typing.

Queue names are checked non-empty literals in `queueAs(...)` and retry `queue`
options, then lowered to Rails symbols. If an app wants centralized queue names,
prefer a shared Haxe constant or typed wrapper consumed by `queueAs(...)`; a
future RailsHx queue-token API should preserve the same literal validation and
generated Rails `queue_as :name` output.

`discardOn(...)` is compiler-lowered, statically checked, and covered by a
Rails runtime discard assertion. Broader adapter-specific failure diagnostics
remain a production integration concern for applications or future
adapter-aware RailsHx helpers.
