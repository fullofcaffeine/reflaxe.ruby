# ActionController Example

One Haxe-authored controller that uses filters, strong params and the Rails
response helpers.

## What It Shows

- `controllers/TodosController.hx` emits a normal `ActionController::Base`
  subclass.
- The `static final lifecycle = { ... }` block emits `before_action`,
  `after_action`, `rescue_from`, `protect_from_forgery` and the other Rails
  class macros.
- `ParamsMacro.requirePermit(...)` emits `params.require(...).permit(...)`.
- The response helpers (`render`, `redirectTo`, `head`, `sendFile`,
  `sendData`, `freshWhen`, `respondTo`) and the `flash`, `session` and
  `cookies` stores emit the Rails calls of the same name.
- `controllers/TodoSession.hx` declares typed session keys
  (`SessionKey.int("visit_count")`). `TodosController.sessionVisit` reads them
  back on the next request; the smoke test's Rails request test checks that
  each value keeps its Ruby class through the JSON session cookie.

## The Mistake It Prevents

A filter that names a method that does not exist, or an `only:`/`except:` list
that names an action that does not exist.

In a plain Rails app, `before_action :authenticate_usr` raises `NoMethodError`
on the first request that runs the filter.
(`npm run test:plain-rails-claims` checks this.)

Try it: in `TodosController`, change `beforeAction(authenticateUser, ...)` to
`beforeAction(authenticateUsr, ...)`. The compile fails:

<!-- error: filter-typo -->
```text
before_action references missing controller method "authenticateUsr".
```

## Run It

```bash
npm run test:action-controller-params
```

The smoke test compiles the example, checks the generated Ruby, and compiles
the invalid fixtures in
`scripts/ci/action-controller-params-smoke.js`. Each invalid fixture must fail.

To see the error yourself, make the edit above. Then use the compile command
in [`examples/README.md`](../README.md#compile-one-example) with
`-D reflaxe_ruby_rails`.

## Generated Output

The reviewed output is in `test/snapshots/m1/action_controller_params`:

- `app/controllers/todos_controller.rb`
- `test/generated/controllers/status_assertion_haxe_test.rb`, from the
  Haxe-authored request test `test_haxe/controllers/StatusAssertionHaxeTest.hx`.
  A runtime `Status` reaches `assert_response` as a Symbol.

`npm run test:snapshots` compares a fresh compile with these files.

## Limits

- This controller shows many features in one file. It is a compiler example,
  not a model for app code.
- It permits params with string field names, which is the lower-level API. App
  code should pass model field refs such as `Todo.f.title`, so that a renamed
  column fails the compile. See `examples/todoapp_rails`.
- This example does not send a request. The Rails runtime tests own that.
