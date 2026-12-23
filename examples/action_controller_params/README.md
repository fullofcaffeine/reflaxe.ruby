# ActionController Example

One Haxe-authored controller that uses filters, strong params and the Rails
response helpers.

## What It Shows

- `controllers/TodosController.hx` emits a normal `ActionController::Base`
  subclass.
- The `static final lifecycle = { ... }` block emits `before_action`,
  `after_action`, `rescue_from`, `protect_from_forgery` and the other Rails
  class macros.
- `ParamsMacro.requirePermit(params(), Todo.railsParamKey, [Todo.f.title, ...])`
  emits `params.require("todo").permit([:title, ...])`. The names come from
  `models/Todo.hx`.
- `redirectTo(Routes.todosPath())` emits `redirect_to(todos_path())`. In a Rails
  app, `rake hxruby:gen:routes` writes `routes/Routes.hx`.
- The response helpers (`render`, `redirectTo`, `head`, `sendFile`,
  `sendData`, `freshWhen`, `respondTo`) and the `flash`, `session` and
  `cookies` stores emit the Rails calls of the same name.
- `controllers/TodoSession.hx` declares typed session keys
  (`SessionKey.int("visit_count")`). `TodosController.sessionVisit` reads them
  back on the next request; the smoke test's Rails request test checks that
  each value keeps its Ruby class through the JSON session cookie.

## The Mistake It Prevents

A filter that names a method that does not exist, or an `only:`/`except:` list
that names an action that does not exist. A permitted field that is not a column
of the model, and a redirect to a route that does not exist, do not compile
either.

In a plain Rails app, `before_action :authenticate_usr` raises `NoMethodError`
on the first request that runs the filter.
(`npm run test:plain-rails-claims` checks this.)

Try it: in `TodosController`, change `beforeAction(authenticateUser, ...)` to
`beforeAction(authenticateUsr, ...)`. The compile fails:

<!-- error: filter-typo -->
```text
before_action references missing controller method "authenticateUsr".
```

A misspelled column in the permit list fails too. Change `Todo.f.title` to
`Todo.f.titel`:

<!-- error: example-permit-typo -->
```text
has no field titel
```

In Rails, a misspelled name in `permit` drops the value without an error. (In
development and test, Rails can log it.)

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
- `app/models/todo.rb`
- `test/generated/controllers/status_assertion_haxe_test.rb`, from the
  Haxe-authored request test `test_haxe/controllers/StatusAssertionHaxeTest.hx`.
  A runtime `Status` reaches `assert_response` as a Symbol.

`npm run test:snapshots` compares a fresh compile with these files.

## Limits

- This controller shows many features in one file. It is a compiler example,
  not a model for app code.
- The nested keys `metadata` and `tags` are written as strings, because they are
  not columns of the model.
- This example does not send a request. The Rails runtime tests own that.
