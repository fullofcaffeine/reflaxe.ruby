# ActiveJob Example

Three Haxe-authored jobs with typed enqueue calls.

## What It Shows

- A `@:railsJob` class emits a normal `ActiveJob::Base` subclass.
- `static final lifecycle = { queueAs(...); retryOn(...); discardOn(...); }`
  emits the Rails class macros `queue_as`, `retry_on` and `discard_on`.
- Each job gets `performLater` and `performNow` with the same argument types
  as its `perform` method. You do not write them.

## The Mistake It Prevents

An enqueue call whose arguments do not match `perform`.

In a plain Rails app, `perform_later` accepts the arguments and enqueues the
job. A wrong count or type fails later, in the worker.
(`npm run test:plain-rails-claims` checks this.)

Try it: in `Main.hx`, change `performLater(42, ...)` to
`performLater("42", ...)`. The compile fails:

<!-- error: job-argument-type -->
```text
String should be Int
... For function argument 'userId'
```

## Run It

```bash
npm run test:active-job
```

The smoke test compiles the example, checks the generated Ruby, and compiles
the invalid fixtures in
`scripts/ci/active-job-smoke.js`. Each invalid fixture must fail.

To see the error yourself, make the edit above. Then use the compile command
in [`examples/README.md`](../README.md#compile-one-example) with
`-D reflaxe_ruby_rails`.

## Generated Output

The reviewed output is in `test/snapshots/m1/active_job`:

- `app/jobs/send_welcome_email_job.rb`
- `app/jobs/retry_probe_job.rb`
- `app/jobs/discard_probe_job.rb`

`npm run test:snapshots` compares a fresh compile with these files.

## Limits

- This example does not enqueue or perform a job. The Rails runtime tests own
  that.
