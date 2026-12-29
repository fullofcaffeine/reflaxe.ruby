# RailsHx Haxe-Authored Testing Design

RailsHx supports two first-class testing paths, and apps can choose per test:

1. Write target-native tests directly in Ruby/Rails, TypeScript, or JavaScript.
2. Write tests in Haxe and compile them to ordinary target test files.

The beginner mental model is simple: Haxe is the authoring language, Rails and
Playwright are still the runners. A Haxe-authored Rails test should feel like a
typed version of a normal Minitest/request test, then compile into a normal
`*_test.rb` file by default. When a test class opts into
`@:railsTestAdapter("rails.rspec")`, the same typed Haxe source compiles into a
normal `*_spec.rb` file. A Haxe-authored browser test should feel like a typed
version of a normal Playwright spec, then compile through Genes into modern
JavaScript that Playwright can run.

Generated RailsHx code should look and behave like hand-written target code. A
team must be able to use ordinary Minitest, RSpec, Rails request tests, Rails
system tests, Playwright, Vitest, or any other Ruby/JS test tool without a
RailsHx-specific runtime. Haxe-authored tests are not mandatory, but they are a
canonical RailsHx path and generated RailsHx apps/scaffolds should default to
them unless the user opts out.

## Inspiration

`../haxe.elixir.codex` has an ExUnit path where:

- Haxe test modules use metadata such as `@:exunit` and `@:test`.
- Haxe test helpers type Phoenix `ConnTest` and `LiveViewTest`.
- Generated output is ordinary ExUnit test code.
- Phoenix-specific semantics stay Phoenix-specific.

RailsHx should follow that architectural lesson, not copy the Phoenix shape.
The target output for Rails is Minitest/RSpec/Rails test files and modern
JavaScript/browser test files.

## Design Goals

- Keep vanilla target-language tests always supported and mixable with
  Haxe-authored tests in the same app.
- Make Haxe-authored tests ergonomic enough that a RailsHx beginner can reach
  for them by default without losing the familiar Rails/Playwright workflow.
- Let Haxe tests reuse typed RailsHx contracts: model fields, route helpers,
  params roots, template refs, component slots, Turbo targets, DOM hooks, and
  typed client payloads.
- Emit ordinary target files that Rails and JS tools can run without RailsHx.
- Avoid raw Ruby/JS string bodies. If target-specific escape hatches are needed,
  make them explicit and searchable.
- Fail closed for filesystem-backed generation. Missing target directories,
  unsafe output paths, missing app test roots, and invalid test class names
  should be compile/generator errors.
- Preserve Rails naming and test conventions in output.

## Non-Goals

- Do not replace Rails/Minitest/RSpec.
- Do not build a custom RailsHx test runner.
- Do not hide broad Ruby tests inside JS materializer strings.
- Do not remove or discourage raw Ruby/Rails/TypeScript/JavaScript tests.
- Do not design a lowest-common-denominator portable test API that feels worse
  than Rails or Playwright. Prefer typed target facades, with shared Haxe
  contracts where they add real value.

## Layer Comparison

| Layer | Source | Output | Best For |
| --- | --- | --- | --- |
| Vanilla Rails tests | `test/**/*.rb` or `spec/**/*.rb` | Same files | Teams already using Rails test tools, migration paths, app-specific assertions. |
| Haxe-authored Rails tests | `test_haxe/**/*.hx` | `test/**/*_test.rb` or `spec/**/*_spec.rb` | Reusing typed model fields, routes, params, template refs, and RailsHx contracts. |
| Vanilla JS/browser tests | `e2e/**/*.spec.ts`, `test/**/*.test.ts` | Same files | Existing Playwright/Vitest suites. |
| Haxe-authored JS/browser tests | `test_haxe_js/**/*.hx` or `e2e_haxe/**/*.hx` | Playwright/Vitest-compatible `.spec.ts`/`.test.ts` or compiled JS | Reusing typed DOM hooks, Turbo event contracts, route constants, and client payloads. |

## Beginner Quick Start

If you are new to RailsHx testing, start with this rule of thumb:

- Use Haxe when the test touches Haxe-owned app contracts: model fields,
  generated route helpers, strong params, HHX template refs, DeviseHx scopes,
  Turbo targets, shared DOM hooks, or typed payloads.
- Use raw Ruby/Rails or TypeScript/JavaScript when the test is clearer in the
  target language, especially for Rails-owned fixtures, gem-owned behavior,
  migration-path checks, or a tiny browser assertion with no shared Haxe
  contracts.

For a Rails model or request test, write Haxe under `test_haxe/**`. Omitting
`@:railsTestAdapter` uses the default `rails.minitest` adapter:

```haxe
import models.Todo;
import models.User;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.ModelTestCase;

@:railsTest("models/todo_haxe_test")
class TodoHaxeTest extends ModelTestCase {
	@:railsTests
	static function define():Void {
		test("incomplete returns only open todos", () -> {
			var user = User.create({name: "owner"});
			Todo.create({title: "ship", isCompleted: false, userId: user.id});
			Todo.create({title: "done", isCompleted: true, userId: user.id});

			assertEqual(["ship"], Todo.incomplete().pluck(Todo.f.title));
		});
	}
}
```

Then run the normal RailsHx test task:

```bash
bundle exec rake hxruby:test
```

Rails still runs generated Ruby/Minitest output under `test/generated/**`.

To emit RSpec instead, keep the same typed DSL and add explicit adapter
metadata:

```haxe
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.ModelTestCase;

@:railsTestAdapter("rails.rspec")
@:railsTest("models/todo_haxe_spec")
class TodoHaxeSpec extends ModelTestCase {
	@:railsTests
	static function define():Void {
		test("compiled to an rspec expectation", () -> {
			truthy(true);
		});
	}
}
```

This emits `spec/generated/models/todo_haxe_spec.rb` and lowers the assertion
to ordinary RSpec `expect(...)` syntax. The compiler rejects adapter/path
mismatches such as `rails.rspec` with an `_test` path.

The generated spec requires `rails_helper`, so the app must already use RSpec:
`rspec-rails` in the `:development, :test` group of the Gemfile, and the files
of `bin/rails generate rspec:install`. RailsHx does not write them.

What runs: `REQUIRE_RAILS=1 npm run test:scaffold-cli`, in the Rails runtime CI
job, makes such an app with `rspec-rails` and `rails generate rspec:install`.
It runs `bundle exec rspec --format documentation` on the spec of an
`hxruby:scaffold --test-adapter rspec` model and on the two specs of
`examples/rails_test_adapters`. Those two specs contain every RSpec expectation
for a value, a response, and a page, in model and request specs. `REQUIRE_RAILS=1 npm run
test:rails-test-helpers` does the same for the mail, job, time, flash, and session
helpers, in Minitest and in RSpec, and it proves that each helper can fail. A lane
fails unless RSpec prints
a passing line for each example. ActionCable channel and connection tests have
no RSpec form: the compiler rejects them.

For a browser test, write Haxe under `e2e_haxe/**` and compile through Genes:

```haxe
import js.lib.Promise;
import rails.test.playwright.Playwright.PW;
import rails.test.playwright.Types.Page;
import reflaxe.js.Async;
import reflaxe.js.Async.await;
import shared.TodoHooks;

PW.testPage("guest reaches the board", Async.async(function(page:Page):Promise<Void> {
	await(page.goto("/todos"));
	await(page.getByRole("button", {name: "Continue as guest"}).click());
	await(PW.see(page.locator(TodoHooks.classSelector(TodoHooks.shellClass))).toBeVisible());
	return Promise.resolve(null);
}));
```

Playwright still runs generated JavaScript from `e2e/generated/**`.

## API Map

| Haxe authoring API | Target output idea |
| --- | --- |
| `test("...", () -> {...})` | Rails `test "..." do ... end` |
| `setup(() -> {...})` / `teardown(() -> {...})` | Minitest setup/teardown blocks |
| `assertResponse(Status.ok)` | `assert_response :ok` |
| `assertRedirectedTo(Routes.todosPath())` | `assert_redirected_to "/todos"` |
| `get(Routes.todosPath())` | `get "/todos"` |
| `responseBody()` / `responseMediaType()` | `response.body` / `response.media_type` |
| `post(path, {params: params(Todo, {title: "Ship"})})` | `post path, params: {"todo" => {title: "Ship"}}` |
| `post(path, {params: {page: "2"}, as: "json"})` | `post path, params: {"page" => "2"}, as: :json` |
| `followRedirect()` | `follow_redirect!` |
| `assertSelect("h1", {text: "Todos"})` | `assert_select "h1", text: "Todos"` |
| `includes(titles, "Ship")` | `assert_includes titles, "Ship"`, or `expect(titles).to include("Ship")` |
| `equal("Saved", flash.notice())` | `assert_equal "Saved", flash[:notice]` |
| `session().get(TodoSession.visitCount)` | `session[:visit_count]` |
| `travelTo(time)`, `travel(2.days(), () -> ...)`, `freezeTime()` | `travel_to time`, `travel(2.days) { ... }`, `freeze_time` |
| `assertRaises(RecordNotFound, () -> ...)` | `assert_raises(ActiveRecord::RecordNotFound) { ... }`, or `expect { ... }.to raise_error(...)` |
| `assertEmails(1, () -> ...)` | `assert_emails(1) { ... }` |
| `assertEnqueuedJobs(1, SomeJob, () -> ...)` | `assert_enqueued_jobs(1, only: SomeJob) { ... }`, or `expect { ... }.to have_enqueued_job(SomeJob).once` |
| `params(User, {todosAttributes: [{title: "Ship"}]})` | `{"user" => {todos_attributes: {"0" => {title: "Ship"}}}}` |
| `fixture(Todo, "ship")` | `todos(:ship)` |
| `create(Card, {title: "Ship"})` | `FactoryBot.create("card", {"title" => "Ship"})` |
| `static var user:User;`, set in `setup` | `@user` |
| `Todo.f.title`, `Todo.railsParamKey` | Rails symbols/param roots such as `:title`, `todo` |
| `PW.testPage("...", page -> ...)` | Playwright `test("...", async ({ page }) => ...)` |
| `TodoHooks.*` in browser tests | Shared selectors/ids/data attrs exported from Haxe |

## Current API Audit

The current Rails test surface is enough for model tests, request tests, basic
setup/teardown, typed request params, DeviseHx integration helpers, and common
assertions. That is the minimum viable RailsHx path for generated app/scaffold
tests to default to Haxe-authored source.

The current browser test surface is intentionally small: Haxe specs compile
through Genes, `PW.testPage(...)` hides Playwright's fixture-destructuring
interop, and typed `Page`/`Locator`/`Expectation` externs cover the todoapp
sentinel. This proves the path without replacing Playwright.

Known gaps. The browser helpers are tracked in `haxe_ruby-5ef1.20`. Track a
new gap as a focused bead before you widen an API:

- Browser tests: typed helpers for common Playwright waits, route assertions,
  Turbo lifecycle waits, and shared hook exports.
- Output modes: decide later whether Haxe-authored browser tests need direct
  TypeScript output, or whether Genes ES modules remain the preferred lane.

## Rails Test API Shape

Rails/Minitest is the default adapter because Rails ships with it and the
todoapp already uses it. Optional adapters such as RSpec must be explicit so
RailsHx does not force dependencies into apps that do not use them.

Example source:

```haxe
package test.models;

import rails.test.ModelTestCase;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import models.Todo;
import models.User;

@:railsTest("models/todo_test")
class TodoTest extends ModelTestCase {
	@:railsTests
	static function define():Void {
		test("incomplete returns incomplete todos", () -> {
			var user = User.create({name: "owner"});
			Todo.create({title: "ship ruby", isCompleted: false, user: user});
			Todo.create({title: "done", isCompleted: true, user: user});

			assertEqual(["ship ruby"], Todo.incomplete().pluck(Todo.f.title));
		});

		test("validates required title", () -> {
			var user = User.create({name: "owner"});
			var todo = Todo.build({user: user, notes: "missing title", isCompleted: false});

			assertFalse(todo.valid());
			assertIncludes(todo.errors().get(Todo.f.title), "can't be blank");
		});
	}
}
```

Possible generated Minitest:

```ruby
require "test_helper"

class TodoTest < ActiveSupport::TestCase
  test "incomplete returns incomplete todos" do
    user = User.create!(name: "owner")
    Todo.create!(title: "ship ruby", is_completed: false, user: user)
    Todo.create!(title: "done", is_completed: true, user: user)

    assert_equal ["ship ruby"], Todo.incomplete.pluck(:title)
  end

  test "validates required title" do
    user = User.create!(name: "owner")
    todo = Todo.new(user: user, notes: "missing title", is_completed: false)

    assert_not todo.valid?
    assert_includes todo.errors[:title], "can't be blank"
  end
end
```

`@:railsTests static function define():Void` is the canonical RailsHx test
declaration host. It is legal Haxe, editor-friendly, and compiler-erased: the
function itself is never emitted. Top-level `rails.test.Dsl.test/setup/teardown`
calls inside it become Rails-native Minitest blocks.

The older method form remains supported for compatibility and for users who
prefer one Haxe function per test:

```haxe
@:railsTest("models/todo_test")
class TodoTest extends ModelTestCase {
	@:test("validates required title")
	public function validatesRequiredTitle():Void {
		// typed Haxe body
	}
}
```

Helper methods in `@:railsTest` classes are not tests unless explicitly marked
with `@:test`; this keeps ordinary helper extraction safe. A test may call a
function of its class, static from a `@:railsTests` block or also instance
from a `@:test` method. RailsHx emits each function that a test reaches as a
private method below the tests, the place where a hand-written Rails test
keeps its helpers, and calls it as `self.create_user(...)`:

```ruby
class TodosHaxeRequestTest < ActionDispatch::IntegrationTest
  test "signed-in users can view their board" do
    user = self.create_user("Haxe Request User", "request-viewer@example.test", "member")
    # ...
  end
  private
  def create_user(name, email, role)
    return User.create(name: name, email: email, role: role, password: "password123", password_confirmation: "password123")
  end
end
```

Minitest runs only public `test_*` methods, so a helper is never a test,
whatever its name. In an RSpec file the helper is a method of the `describe`
block. A helper uses the adapter of its file, so an assertion in it emits
`assert_*` or `expect(...)`. A helper of another `@:railsTest` class is a private method of
that class, so its use is a compile error (RHX2027). Earlier releases emitted no helper, so such a call raised
NameError when the test ran (`haxe_ruby-5ef1.40`).

A variable of the test class holds what `setup` makes. It is an instance
variable of the Rails test, also when the Haxe variable is static, as it must be
for a `@:railsTests` block:

```haxe
static var user:User;

@:railsTests
static function define():Void {
	setup(() -> {
		user = User.create({name: "Ada", email: "ada@example.test"});
	});

	test("shows the board", () -> {
		get(Routes.todosPath());
		includes(responseBody(), user.name);
	});
}
```

```ruby
setup do
  @user = User.create(name: "Ada", email: "ada@example.test")
end
```

Rails makes a new test object for each test, so each test starts with an unset
variable. For this reason, an initial value is an error (RHX2026): nothing would
run it. A name that Rails uses for its own state, such as `response`, is the
same error.

Tests can share helpers through a Haxe base class that extends
`ModelTestCase` (or another `rails.test` base) and that the `@:railsTest`
classes extend. The generated Rails class extends the Rails test case, not
that base, so RailsHx emits each base function that a test reaches as a
private method of the test class too, as `examples/rails_test_adapters`
shows with `AdapterModelTestBase`. An instance function is found by name from
the test class, as Ruby finds it, so an override in the test class wins. The
base itself gets no Ruby class: its superclass has no Ruby constant, so the
file that earlier releases wrote raised NameError when Rails loaded it. A
base that does not extend a `rails.test` class keeps its Ruby class, and its
static members are reached through it. A variable of the base is an
instance variable of the test too. A `super` call, or two reached functions with
the same Ruby name (a static function of the base and a nearer one), is RHX2030,
because the one Ruby class holds one method for each name. Earlier releases emitted no
inherited helper, so the call raised NoMethodError (`haxe_ruby-5ef1.47`).

The Haxe API should prefer Rails-shaped concepts but typed RailsHx refs:

- `Todo.f.title` instead of `:title` where the field is model-owned.
- `Routes.todosPath()` instead of `"/todos"` where route helpers exist.
- `Template.of(TodoIndexView)` where a template identity matters.
- `params(Todo, {...})` for the payload of a request.

## Rails Request Test API Shape

Example source:

<!-- unchecked: the example app is not in this repository; TodosHaxeRequestTest.hx of the todoapp has the same calls -->
```haxe
package test.controllers;

import rails.action_controller.Status;
import rails.test.RequestTestCase;
import rails.test.Assert.*;
import rails.test.Request.*;
import models.Todo;
import models.User;
import routes.Routes;

@:railsTest("controllers/todos_controller_test")
class TodosControllerTest extends RequestTestCase {
	@:railsTests
	static function define():Void {
		test("create permits typed params and redirects", () -> {
			var user = User.create({name: "owner"});

			assertDifference(() -> Todo.count(), 1, () -> {
				post(Routes.todosPath(), {
					params: params(Todo, {
						title: "from params",
						notes: "typed notes",
						isCompleted: true,
						userId: user.id
					})
				});
			});

			assertRedirectedTo(Routes.todosPath());
			var todo = Todo.order(Todo.f.id.asc()).last();
			assertEqual("from params", todo.title);
			assertFalse(todo.isCompleted);
		});
	}
}
```

`rails.test.Request` has `get`, `post`, `patch`, `put`, `delete`, and `head`.
They lower to the ActionDispatch helpers and take a Rails-shaped options object:

<!-- compile: request-test -->
```haxe
post(Routes.todosPath(), {params: params(Todo, {title: "from haxe request", priority: Urgent})});
assertRedirectedTo(Routes.todosPath());
followRedirect();
assertSelect("span.priority-pill", {text: "Urgent"});
```

`params(Todo, {...})` checks each name against the columns and external
attributes of `Todo`, and each value against the type of its column. A `String`
is always correct, because a form sends text. It lowers to a params hash with
the model root and snake_case keys. In Rails, a misspelled key is dropped and
the test can pass without a check:

<!-- error: request-params-field -->
```text
params field "titel" is not a column or an external attribute of Todo.
```

`RequestParams.model(Todo.railsParamKey, {...})` is the older form. It checks
the names only.

For params that are not a model form, pass a plain object. RailsHx sends its
names as you write them, and nested objects stay nested:
`get(path, {params: {filter: {due_on: "2027-01-01"}}})`.

### Nested attributes

A form with `fields_for` sends the attributes of an association too. Name them as
Rails does, `<association>Attributes`: a list for a `@:hasMany`, and one object for
a `@:hasOne` or a `@:belongsTo`. Each name and value is checked against the model of
the association:

<!-- unchecked: the todoapp has no nested attributes; test/fixtures/rails_test_helpers compiles and runs such a call -->
```haxe
patch("/boards/" + board.id, {
	params: params(Board, {
		cardsAttributes: [{id: first.id, _destroy: true}, {title: "Four"}]
	})
});
```

```ruby
patch("/boards/#{board.id}", params: {"board" => {cards_attributes: {"0" => {id: first.id, _destroy: true}, "1" => {title: "Four"}}}})
```

Haxe has one limit. When all values in the whole call are literals, it reports
`Arrays of mixed types` for records with different fields. Write one value as a
variable, or give the records the same fields.

A form numbers the records of a list in the same way. The association needs
[`@:acceptsNestedAttributes`](railshx-query-guide.md#nested-attributes), and the
action must permit the names. The compiler gives the warning `RHX2056` when the
metadata is missing.

### Flash, session and cookies

`flash`, `session()` and `cookies()` read what the last request left, with the names
that the controller uses. Declare a name once, with `FlashKey.of`, `CookieKey.of` or a
factory of `SessionKey`. A misspelled name or a value of another type does not compile. See the
[controller guide](railshx-controller-guide.md#stores-request-response-and-status):

<!-- unchecked: the keys are in the controller guide; test/fixtures/rails_test_helpers compiles and runs these calls -->
```haxe
post(Routes.todosPath(), {params: params(Todo, {title: "Ship"})});
equal("Todo created", flash.notice());
nilValue(flash.get(TodoFlash.warning));
equal(1, session().get(TodoSession.visitCount));
equal("open", cookies().get(TodoCookies.filter));
```

```ruby
assert_equal("Todo created", flash()[:notice])
assert_nil(flash()[:warning])
assert_equal(1, session()[:visit_count])
assert_equal("open", cookies()[:todo_filter])
```

Read them after the first request. Before it, Rails has no session. A cookie that the
controller deleted reads as an empty text, and one that no response sent is `null`. A
signed or an encrypted cookie reads as its encoded text.

### Encoders

`as` names a request encoder of Rails: `"json"`, or `"turbo_stream"` with the
`turbo-rails` gem. Earlier releases emitted the name as a String. Rails finds an
encoder only by a Symbol, so such a test sent an ordinary form.

## Rails Fixtures

`import rails.test.Fixtures.*` gives typed access to the YAML fixtures that Rails
owns:

<!-- unchecked: the todoapp has no fixtures; the case fixture-label compiles this call -->
```haxe
equal("Ship", fixture(Todo, "ship").title);
```

It lowers to `todos(:ship)`, and the result is a `Todo`. The compiler reads
`test/fixtures/todos.yml` or `spec/fixtures/todos.yml`. A missing file, or a
label that is not in the file, does not compile:

<!-- error: fixture-label -->
```text
fixture(Todo, "shpi"): todos.yml has no such label. It has: ship, write_docs.
```

Rails loads the files, so the test helper needs `fixtures :all`, which `rails new`
writes. When a file has ERB, Rails makes labels at run time, and RailsHx does not
check the label.

## FactoryBot

If your test suite uses [FactoryBot](https://github.com/thoughtbot/factory_bot),
keep the factory definitions in Ruby. Load the gem and the definitions in
your test setup. Apps that use only Rails fixtures or model methods need
no extra gem.

Import `rails.test.Factories.*` and `rails.test.FactoryTrait`. With a
`card` factory that defines the `assigned` trait, a test can write

<!-- unchecked: the rails_test_helpers fixture runs these calls in Minitest and RSpec with the real gem -->
```haxe
var draft:Card = build(Card, {title: "Draft", assignedTo: "Sam"});
var saved:Card = create(Card, {title: "Saved"});
var assigned = FactoryTrait.of(Card, "assigned");
var cards:Array<Card> = createList(Card, 2, assigned, {title: "Batch"});
```

`build` returns an unsaved record. `create` saves one record and `createList`
saves the requested number. The factory name is the model's `railsParamKey`.
Haxe checks the column names and value types in the override literal.
The generated hash uses Ruby column names such as `assigned_to` and
respects an explicit `@:native` name. A trait
belongs to one model and precedes the overrides. FactoryBot checks that
the Ruby factory and its trait exist when the test runs.

See the [Ruby definitions](../test/fixtures/rails_test_helpers/factories.rb)
and the [shared checks](../test/fixtures/rails_test_helpers/src_haxe/test_haxe/HelperChecks.hx).

## Assertions

`assertDifference(() -> Todo.count(), 1, () -> { ... })` and
`assertNoDifference(() -> Todo.count(), () -> { ... })` lower to Rails'
native `assert_difference` / `assert_no_difference` block helpers with typed
Haxe model/query expressions inside the measurement lambdas.

Route helpers, model refs, assertions, and Devise test helper scopes remain
typed Haxe inputs; Rails still receives normal Minitest/ActionDispatch output.

`includes(collection, value)` and `notIncludes(collection, value)` give the value the
type of the elements, so `includes(roles, Admin)` needs no `Role.`. A value that the
collection cannot have does not compile, because the check never passes:

<!-- error: test-includes-type -->
```text
[RHX2053] The value has the type Int, and the collection has String values. This check cannot pass.
```

With `notIncludes` such a check always passes and tests nothing. When the collection
is a String, Ruby raises a `TypeError` instead. Both are a warning, and
`-D reflaxe_ruby_strict_test_values` makes it an error. The same warning is for a
value that can be equal but that Haxe does not check, such as the text `"admin"` in a
list of roles.

### Mails and jobs

`rails.test.ActionMailerAssert` has `assertEmails(count, body)` for the mails that
the body sends, and `assertEnqueuedEmails(count, body)` for the mails that it puts in
the queue. `rails.test.ActiveJobAssert` has `assertEnqueuedJobs(count, SomeJob, body)`
and `performEnqueuedJobs(body)`. A spec gets the matchers of rspec-rails:

```ruby
expect { SendWelcomeEmailJob.perform_later(user) }.to have_enqueued_job(SendWelcomeEmailJob).once
expect { user.save() }.not_to have_enqueued_mail
```

rspec-rails has no matcher for a mail that is sent. There `assertEmails` stays
`assert_emails`, the method of Rails.

### Time

`rails.test.TimeTravel` changes the time that the app sees. A call with a function
changes it for that function. A call without one changes it until the end of the
test, and Rails then restores it:

<!-- unchecked: the calls are in test/fixtures/rails_test_helpers, which compiles and runs them -->
```haxe
import rails.test.TimeTravel.*;
import ruby.Date;

using rails.active_support.Durations;

freezeTime();
travelTo(new Date(2026, 12, 24), () -> truthy(offer.isOpen()));
travel(2.days(), () -> falsy(offer.isOpen()));
```

```ruby
freeze_time()
travel_to(Date.new(2026, 12, 24)) { assert(offer.is_open()) }
travel(2.days()) { assert_not(offer.is_open()) }
```

`travelTo` takes a `ruby.Date`, a `ruby.Time`, or a
`rails.active_support.TimeWithZone`, such as a column or `2.days().fromNow()`. It
does not take the Haxe `Date`, which Rails cannot read. `travelBack()` restores the
time before the end of the test. Rails does not allow `travelTo` with a function
inside another one.

Possible generated Minitest:

```ruby
class TodosControllerTest < ActionDispatch::IntegrationTest
  test "create permits typed params and redirects" do
    user = User.create!(name: "owner")

    assert_difference "Todo.count", 1 do
      post "/todos", params: {
        todo: {
          title: "from params",
          notes: "typed notes",
          is_completed: true,
          user_id: user.id
        }
      }
    end

    assert_redirected_to "/todos"
    todo = Todo.order(id: :asc).last
    assert_equal "from params", todo.title
    assert_not todo.is_completed
  end
end
```

## JS And Browser Test API Shape

The first browser slice targets Playwright-compatible JavaScript emitted by the
existing Haxe-to-JS + Genes ES-module lane. Vanilla TypeScript Playwright specs
remain first-class; Haxe-authored browser tests are the canonical RailsHx typed
authoring path for specs that benefit from typed RailsHx hooks, route constants,
Turbo contracts, or shared client payloads.

Example source:

```haxe
package e2e;

import js.lib.Promise;
import rails.test.playwright.Playwright.PW;
import rails.test.playwright.Types.Page;
import reflaxe.js.Async;
import reflaxe.js.Async.await;
import shared.TodoHooks;

class TodoBrowserTest {
	static function main():Void {
		PW.testPage("creates a task through Turbo/importmap-backed Rails form flow", Async.async(function(page:Page):Promise<Void> {
			await(page.goto("/todos"));
			await(PW.see(page.locator(TodoHooks.classSelector(TodoHooks.shellClass))).toBeVisible());

			await(page.getByLabel("What should ship next?").fill("Typed browser test"));
			await(page.getByLabel("Why does it matter?").fill("Haxe reused shared hooks."));
			await(page.getByRole("button", {name: "Add task"}).click());

			await(PW.see(page.getByText("Task added to open work")).toBeVisible());
			return Promise.resolve(null);
		}));
	}
}
```

Generated Playwright-compatible JavaScript is ordinary ES module output:

```js
import * as PlaywrightApi from "@playwright/test";

PlaywrightApi.test("creates a task through Turbo/importmap-backed Rails form flow", async function ({ page }) {
  await page.goto("/todos");
  await PlaywrightApi.expect(page.locator(".todo-shell")).toBeVisible();
});
```

The `rails.test.playwright.PW` facade owns the one JavaScript interop seam
Playwright requires: fixture destructuring (`async ({ page }) => ...`). App
tests call `PW.testPage(name, page -> ...)`, keep typed `Page`/`Locator`
completion, and use `Async.async(...)` so Genes emits a native async callback.
If direct TypeScript emission becomes necessary later, it should be a narrow
test-output mode with snapshots rather than the default browser-test path.

## Output Ownership

Haxe-authored tests should have explicit output roots:

- Rails tests: `test/generated/**/*_test.rb` by default.
- RSpec adapter: `spec/generated/**/*_spec.rb`.
- Playwright tests: Genes emits the module tree under
  `e2e/generated/<suite>/`, and the runner writes a tiny disposable
  `e2e/generated/<suite>.spec.js` wrapper that imports the real entry so
  Playwright's default discovery sees it. The generated
  `e2e/generated/package.json` contains `{ "type": "module" }`. Direct `.ts`
  emission remains a possible future mode.

Generated test files should be safe to delete and regenerate. User-authored
vanilla tests should live outside generated roots and must never be overwritten.

## Todoapp Migration Path

The todoapp should keep its current vanilla Rails fixtures:

- `examples/todoapp_rails/src/rails/test/models/todo_test.rb`
- `examples/todoapp_rails/src/rails/test/models/user_test.rb`
- `examples/todoapp_rails/src/rails/test/controllers/todos_controller_test.rb`
- `examples/todoapp_rails/src/e2e/todoapp.spec.ts`

The first Haxe-authored test example should live alongside them, not replace
them:

- `examples/todoapp_rails/src/test_haxe/models/TodoTest.hx`
- `examples/todoapp_rails/src/test_haxe/controllers/TodosControllerTest.hx`
- `examples/todoapp_rails/src/e2e_haxe/TodoappBrowserSpec.hx`

The materializer should copy vanilla tests and generated tests into the
disposable Rails app. This lets reviewers compare the vanilla and Haxe-authored
forms while Rails still executes ordinary test files.

## Implementation Plan

1. Add design-only examples and snapshots for Haxe-authored Rails test output.
2. Implement minimal `rails.test.Assert`, `rails.test.Dsl`, and
   `rails.test.ModelTestCase`.
3. Implement `@:railsTest("path")` lowering to Minitest files under
   `test/generated` by default and RSpec files under `spec/generated` when
   `@:railsTestAdapter("rails.rspec")` is present, with
   `@:railsTests static function define():Void` as the canonical
   compiler-erased declaration host and explicit `@:test` methods as
   compatibility.
4. Add request-test helpers: `get`, `post`, `assertResponse`,
   `assertRedirectedTo`, `assertDifference`, and `assertNoDifference`.
5. Add todoapp Haxe-authored tests in parallel with the existing Ruby fixtures.
6. Add Playwright Haxe authoring through Genes ES-module output; keep vanilla
   TypeScript specs fully supported in parallel.

## Open Questions

- Which additional framework adapters should be package-provided after the
  built-in Minitest/RSpec adapters.
- Whether Haxe-authored Playwright needs a later TypeScript output mode for
  richer editor integration, or whether Haxe-to-JS plus typed externs remains
  sufficient.
- Whether generated test output should be checked into app repos by default or
  treated like build output. RailsHx examples should commit snapshots here, but
  generated user app policy may differ.
