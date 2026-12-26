# RailsHx Controller And Params Guide

RailsHx controllers should feel like normal Rails controllers with Haxe checking
the parts Rails usually discovers at runtime: strong-param field names,
controller helper calls, filters, response statuses, request/response access,
and render locals.

Rails remains the output contract. RailsHx lowers typed Haxe APIs to ordinary
`ActionController::Base` classes, Rails strong parameters, Rails filters, and
Rails render/redirect/head calls. For the Rails concepts, keep the official
guides nearby:

- [Action Controller Overview](https://guides.rubyonrails.org/action_controller_overview.html)
- [Layouts and Rendering in Rails](https://guides.rubyonrails.org/layouts_and_rendering.html)
- [Action View Overview](https://guides.rubyonrails.org/action_view_overview.html)

The local compiler-architecture inspiration is `../haxe.elixir.codex`: use the
same PhoenixHx lesson of typed surfaces plus macros/registries, but adapt the
output to Rails instead of copying Phoenix concepts directly.

Controllers normally pair with generated typed route helpers from
`routes.Routes`. Those externs are generated from Rails output in both
ownership modes: Rails-owned `config/routes.rb` for adoption apps, or
Haxe-owned `@:railsRoutes` sources that first emit `config/routes.rb`. See
[RailsHx Routing Design](railshx-routing-design.md) and the focused
`examples/rails_routes_dsl` fixture for the route source-of-truth contract.

## Controller Setup

Annotate a Haxe class with `@:railsController` and extend
`rails.action_controller.Base`:

```haxe
package controllers;

import models.Todo;
import rails.action_controller.Status;
import rails.macros.ControllerDsl.*;
import routes.Routes;
import views.TodoIndexView;

@:railsController
class TodosController extends rails.action_controller.Base {
	public function index() {
		var todos = Todo.incomplete()
			.includes(Todo.a.user)
			.order(Todo.f.title.asc())
			.limit(10)
			.toArray();
		renderView(TodoIndexView, {todos: todos, todoCount: todos.length});
	}

	public function create() {
		Todo.create(permit(Todo, [title, notes]));
		flash.notice("Todo queued");
		redirectToLocation(Routes.todosPath(), {status: Status.seeOther});
	}

	public function show() {
		var todo = Todo.find(params().route("id"));
		render({plain: todo.title});
	}
}
```

Generated Ruby is Rails-shaped:

```ruby
class TodosController < ApplicationController
  def index()
    todos = Todo.incomplete().includes(:user).order(title: :asc).limit(10).to_a()
    self.render(template: "controllers/todos/index", locals: {todos: todos, todo_count: todos.length})
  end
  def create()
    Todo.create(self.params().require("todo").permit([:title, :notes]))
    self.flash()[:notice] = "Todo queued"
    self.redirect_to(self.todos_path(), status: :see_other)
  end
  def show()
    todo = Todo.find(self.params()[:id])
    self.render(plain: todo.title)
  end
end
```

### Route Params

`params().route("id")` reads a segment of the route. Its type is `PathParam`:
the text of the URL, which is never null. `find` takes it for an integer key
and for a `String` key such as a UUID.

- Rails converts the text, as in `Todo.find(params[:id])`. When the text names
  no record, for example `/todos/abc`, Rails answers 404. You write no
  conversion and no fallback.
- When a `@:railsRoutes` class routes to the action, the compiler checks the
  name. In an action below `/projects/:project_id/todos/:id`, the names are
  `"project_id"` and `"id"`.

<!-- error: route-param-typo -->
```text
[RHX2063] TodosController.complete: the route /todos/:id/complete has no segment "idd". Did you mean "id"? For a query parameter, use params().get("idd").
```

- An optional segment, such as `:year` in `reports(/:year)`, can be absent.
  Read it with `params().get("year")`, which is a `Null<String>`.
- In an app with a Rails-owned `config/routes.rb`, the compiler does not know
  the segments and does not check the name.

### The `new` Action

Haxe reserves `new` for the constructor, so write Rails' `new` action as a
method with another name and give it the Ruby name with `@:native("new")`.
The route DSL names this action `newAction` and stops the compile when a route
reaches a `newAction` method without the metadata:

```haxe
@:native("new")
public function newAction():Void {
	renderView(InvoiceNewView, {
		formInvoice: Invoice.build({})
	});
}
```

The controller gets an ordinary `def new`, and
`resources(Invoice, InvoicesController, {only: [index, newAction, create]})`
routes `:new` to it. The compiler tells this method apart from a Haxe
constructor by its source name (`newAction`), so a controller can have both.
Rails creates a controller object for each request itself, so RailsHx emits
no constructor: a constructor may only call `super` with its own arguments.
Code in a constructor, or an instance variable with an initial value (which
Haxe sets in the constructor), would never run, so the compile stops with
RHX2029; run per-request setup in a `beforeAction` callback instead. Mailers,
jobs, channels, and ActionCable connections follow the same rule, with a
mailer `beforeAction` callback (`rails.macros.MailerDsl`), `perform`,
`subscribed()`, and `connect()` as the place for that code.
`test/fixtures/rails_namespaces` requests such an action under
`npm run test:rails-integration`.

### Actions And Private Methods

Rails runs every public instance method of a controller as an action. A route
can name it, and so can a dynamic `:action` segment in a Rails-owned
`config/routes.rb`. So declare the actions `public`, and declare helpers and
filters without `public`: a Haxe method without an access modifier is private.
The compiler emits each private Haxe instance method below one Ruby `private`
line, as a Rails author would write it:

```ruby
class UsersController < ApplicationController
  before_action :require_admin
  def index()
    self.render_index(current_user(), User.new(role: "member"), nil, "ok")
  end
  private
  def render_index(current_user, form_user, rejected_user, status)
    self.render(template: "users/index", locals: {...}, layout: "application", status: status.to_sym())
  end
  def require_admin()
    ...
  end
end
```

Rails still calls a private method as a filter (`before_action`,
`after_action`, `around_action`, `skip_before_action`), as a `rescue_from`
handler, and through `helper_method`. The `self.render_index(...)` call works
because Ruby allows a call of a private method on `self`. A request through a
route that names a private method finds no action, and Rails answers 404.
Static methods are not actions in either case.

The route DSL rejects a private method as a route target at compile time, and
so does an `only:`/`except:` list of the lifecycle DSL (`RHX2024`): Rails never
matches such a name, and raises `AbstractController::ActionNotFound` for it
when `config.action_controller.raise_on_missing_callback_actions` is on.
`externalTo("legacy/posts#show")` names a Rails-owned controller, which the
compiler cannot read, so it is not checked.

Haxe also lets other receivers call a private method: a static method of the
class, a public property whose getter is private, and `@:privateAccess`. The
compiler writes those calls as `receiver.__send__(:name, ...)`. Reflection
(`Reflect.field`, `Reflect.getProperty`) finds public Ruby methods only, so it
does not see the private methods of a controller.

Earlier releases emitted every Haxe method as a public Ruby method. A helper
such as `requireAdmin` was then an action, and a route to it skipped the
filters that `only:` scopes to the real actions (`haxe_ruby-fj0j.41`). Ruby code
that called such a helper from outside the controller now gets
`NoMethodError`: make the Haxe method public if it is part of the controller's
Ruby interface. The todoapp test
`examples/todoapp_rails/src/rails/test/controllers/controller_actions_test.rb`
and `npm run test:action-controller-params` check this in Rails.

### Instance Variables

The compiler declares each instance variable with `attr_accessor`, and the
reader and the writer are methods, so they follow the same rule. The accessor
of a private Haxe variable is below the Ruby `private` line, and a public
variable that only the controller writes, `public var title(default, null)`,
gets a public `attr_reader` and a private `attr_writer`:

```ruby
class TallyController < ApplicationController
  before_action :load_heading
  def index()
    self.render(plain: self.heading)
  end
  def self.heading_of(controller)
    return controller.__send__(:heading)
  end
  private
  attr_accessor :heading
  def load_heading()
    self.heading = "Tally"
  end
end
```

A filter sets the variable and the action reads it on `self`, which Ruby
allows for a private accessor. An access on another controller object, which
Haxe allows in the class, a static method, and with `@:privateAccess`, uses
`__send__`. Views still read `@heading`. Earlier releases declared every
accessor public, so `action_methods` listed `heading` and `heading=`, and a
route that named the reader ran it (`haxe_ruby-fj0j.43`). The same holds for
mailers and channels. Jobs and ActionCable connections keep public accessors
by default, because Rails runs none of their methods by name for a client and
Ruby code may call the accessors; `-D reflaxe_ruby_private_members` applies the
rule to them too. A variable that you
declare `public` with a public writer stays public, and the compiler warns
(`RHX2033`), because a route can name its writer;
`-D reflaxe_ruby_strict_public_artifact_variables` makes the warning an
error. `npm run test:action-controller-params` runs the `rails_private_state`
fixture's controller in Rails.

### Namespaced Controllers

The packages below `controllers` are the Rails namespace, as directories are
in a hand-written Rails app:

| Haxe class | Ruby constant | Output file |
| --- | --- | --- |
| `controllers.PostsController` | `PostsController` | `app/controllers/posts_controller.rb` |
| `controllers.admin.PostsController` | `Admin::PostsController` | `app/controllers/admin/posts_controller.rb` |

The output uses the compact form of the Rails generators
(`class Admin::PostsController < ApplicationController`). Zeitwerk defines
`Admin` from the directory, and the form also works when `Admin` is a class,
such as a Devise `Admin` model. Routes reach the class through typed targets
(`to(AdminPostsController, audit)`), and Rails looks up its implicit views
under `app/views/admin/posts/`. Models, mailers, jobs, and channels follow
the same rule below `models`, `mailers`, `jobs`, and `channels`; an
association to a namespaced model gets its `class_name:` from the field type.

When your packages have another layout, `@:native` gives the Rails name:

```haxe
package exports;

@:railsController
@:native("Reporting::ExportsController")
class ExportsController extends controllers.ApplicationController {}
```

The class is `Reporting::ExportsController` in
`app/controllers/reporting/exports_controller.rb`, and a typed route to it is
`reporting/exports#create`. This works for models, mailers, jobs, and channels
too. The key of a model form has the namespace, as in Rails.

Packages above the root do not namespace. Two classes that map to one Rails
file (`shop.controllers.PostsController` and `blog.controllers.PostsController`)
stop the compile.

The app needs no `app/controllers/admin.rb` or `app/models/billing.rb`:
Zeitwerk defines `Admin` and `Billing` from the directories, and one namespace
can span `app/controllers`, `app/models` and `app/jobs`. A plain `require` of
such a file raises `NameError`, because only Zeitwerk defines the namespace
module. `npm run test:rails-integration` boots a namespaced app
(`test/fixtures/rails_namespaces`): it runs `zeitwerk:check`, loads each
namespaced controller, model and job first in its own process, and runs the
app's request, model and job tests.

A namespaced model keeps Rails' model naming. `models.billing.Invoice.railsParamKey`
is `billing_invoice`, the `param_key` that ActiveModel derives from
`Billing::Invoice`. So `<form_with scope=${Invoice.railsParamKey}>` posts
`billing_invoice[number]`, `ParamsMacro.requirePermit(..., Invoice.railsParamKey, ...)`
reads `params.require("billing_invoice")`, and `RequestParams.model` posts the
same key: the HHX form, the controller, a Rails-owned `form_with model:` and a
Rails scaffold request all agree. Route the model's resources inside the
matching namespace (`namespace("billing", { resources(Invoice, ...); })`):
Rails then defines `billing_invoices` and `billing_invoice`, the route keys
that its polymorphic routes derive from `Billing::Invoice`. This holds for
the table that `rails generate model billing/invoice` makes too:
with `@:railsModel("billing_invoices")`, the compiler prints
`resources :invoices` inside the namespace, not `billing_billing_invoices`. Rails drops the
namespace from these names only when the module calls `isolate_namespace`
(an engine). Such a model declares its own key, and every consumer uses it:
`public static inline final railsParamKey:ModelKey<Invoice> = ModelKey.named("invoice");`.

## Strong Params

For a JSON body that is not the columns of one model, use `jsonBody`
([JSON API Guide](railshx-json-guide.md#a-request-body)).

`permit` of `rails.macros.ControllerDsl` names the model and its attributes:

```haxe
var todo = Todo.build(permit(Todo, [title, notes]));
```

```ruby
todo = Todo.new(self.params().require("todo").permit([:title, :notes]))
```

Each name must be a `@:railsColumn` or a `@:railsExternalAttribute` of the
model. Rails drops a misspelled name and gives no error. Haxe stops the compile at the
name and proposes the correct one.

`ParamsMacro.requirePermit` does the same with field refs. Use it for nested
params, or outside a controller:

```haxe
ParamsMacro.requirePermit(
	this.params(),
	Todo.railsParamKey,
	[Todo.f.title, Todo.f.notes, Todo.f.userId]
);
```

This checks that refs belong to the same typed params root and lowers Haxe names
to Rails names:

```ruby
self.params().require("todo").permit([:title, :notes, :user_id])
```

The Haxe result is the nominal `PermittedParams<Todo>`, while the runtime value
is still Rails' own `ActionController::Parameters`. Model-generated
`create`/`createBang`/`build` and instance `update` overloads accept the matching
model scope as one positional argument, so `Todo.create(attrs)` remains the
normal Rails strong-params call. It is deliberately not treated as the
string-key anonymous-object carrier used by inline typed writes, and no
`Dynamic`, cast, wrapper object, or field-by-field reprojection is involved.
`ParamsMacro.mergeField(attrs, Todo.f.userId, currentUser.id)` preserves the
same model scope and rejects a field ref from another model.

### JSON Columns

A column with `dbType: "json"` or `"jsonb"` takes any JSON value: an object, an
array, or a plain value. Name it like each other column:

```haxe
Category.create(permit(Category, [title, prefs]));
```

```ruby
self.params().require("category").then { |attributes| attributes.except(:prefs).permit([:title]).merge(attributes.slice(:prefs).to_unsafe_h()) }
```

Only `prefs` arrives in full. `permit` still checks each other key, so a request
cannot set a column that you did not name. RailsHx does not use
`permit(prefs: {})`, because Rails then drops an array of objects.

The keys in `prefs` come from the request. To accept only some of them, name
them in the fourth argument of `ParamsMacro.requirePermit`. Then only these
keys arrive.

Write such a key as the type of the column has it. A JSON value keeps the Haxe
names of its keys, so `{prefs: ["fontSize"]}` permits `:fontSize`. In a column
without a list of keys, such as `Dynamic`, the name gets the Ruby spelling
`:font_size`.

A JSON column inside nested params takes a plain value, an object, or an array
of plain values. For an array of objects, Rails needs the keys, and RailsHx
takes them from the type of the column. A column `steps` with the type
`Array<{title:String, ?dueOn:String}>` gives:

```ruby
{cards_attributes: [:steps, {steps: [:title, :dueOn]}, {steps: {}}, {steps: []}]}
```

A key that the type does not have is dropped. A type without a fixed list of keys,
such as `Array<Dynamic>`, gives warning `RHX2058`, and
`-D reflaxe_ruby_strict_nested_json` makes it an error. A column with the type
`Dynamic` or `{}` gives no warning, and Rails still drops an array of objects
there.

### Nested Params

Nested strong params use the optional fourth argument:

```haxe
ParamsMacro.requirePermit(
	this.params(),
	Todo.railsParamKey,
	[Todo.f.title],
	{metadata: ["source", "priority"], tags: []}
);
```

Generated Ruby:

```ruby
self.params().require("todo").permit([:title, {metadata: [:source, :priority]}, {tags: []}])
```

The fourth argument exists because mixed Haxe arrays like
`["title", {metadata: ["source"]}]` require an `Array<Dynamic>` cast before the
macro can inspect them. RailsHx keeps the default authoring path cast-free.

Failure modes are compile-time where Haxe has enough information:

```haxe
ParamsMacro.requirePermit(this.params(), Todo.railsParamKey, [Todo.f.missing]);
ParamsMacro.requirePermit(this.params(), Todo.railsParamKey, [User.f.name]);
```

The first fails because the model has no such field. The second fails because
the permitted field belongs to a different model than the typed params root.

## Lifecycle

A controller declares its filters and rescues in a static `lifecycle` field. A
controller without filters needs no such field.

Lifecycle declarations are contextual to `@:railsController`. Haxe does not
allow arbitrary function calls directly in a class body, so RailsHx uses the
closest valid-Haxe shape: a static block containing macro calls. The macro calls
validate method, action, and exception references, then the Ruby compiler erases
the field into Rails class macros.

```haxe
import rails.active_record.RecordNotFound;
import rails.action_controller.ForgeryProtectionStrategy;
import rails.action_controller.InvalidAuthenticityToken;
import rails.macros.ControllerDsl.*;

static final lifecycle = {
	protectFromForgery({with: ForgeryProtectionStrategy.exception, prepend: true, except: [index]});
	beforeAction(authenticateUser, {only: [create]});
	afterAction(auditResponse, {only: [create]});
	beforeAction(loadTenant, {except: [index]});
	skipBeforeAction(loadTenant, {only: [runtimeOk]});
	rescueFrom(RecordNotFound, notFound);
	rescueFrom(InvalidAuthenticityToken, csrfFailure);
}

function authenticateUser() {
	var method = request.requestMethod();
}

function auditResponse() {
	var status = response.status();
}

function loadTenant() {
	var path = request.path();
}

function notFound(e:RecordNotFound) {
	render({plain: "Todo not found", status: Status.notFound});
}

function csrfFailure(e:InvalidAuthenticityToken) {
	render({plain: "Invalid CSRF token", status: Status.forbidden});
}

public function create() {}
public function runtimeOk() {}
public function index() {}
```

Generated Ruby:

```ruby
protect_from_forgery with: :exception, prepend: true, except: [:index]
before_action :authenticate_user, only: [:create]
after_action :audit_response, only: [:create]
before_action :load_tenant, except: [:index]
skip_before_action :load_tenant, only: [:runtime_ok]
rescue_from ActiveRecord::RecordNotFound, with: :not_found
rescue_from ActionController::InvalidAuthenticityToken, with: :csrf_failure

def authenticate_user()
  method = self.request().request_method()
end
```

This avoids stale lifecycle strings. `authenticateUser`, `create`, and
`RecordNotFound` are Haxe references, not unchecked strings. The compiler
rejects missing callback methods, missing action names in `only`/`except`, and
malformed lifecycle block contents. `rescueFromNamed("Ruby::Constant", handler)`
exists as a checked interop escape when no typed exception extern exists yet.
`skipBeforeAction`, `skipAfterAction`, and `skipAroundAction` use the same typed
method/action validation as the corresponding filter declarations and lower to
ordinary Rails `skip_*_action` class macros.
An `aroundAction` handler takes the action as its block and calls it where the
action runs:

```haxe
static final lifecycle = {
	aroundAction(useLocale);
};

@:rubyBlockArg
function useLocale(action:() -> Void):Void {
	I18n.withLocale(I18n.defaultLocale, action);
}
```

`protectFromForgery(...)` keeps the Rails concept recognizable while avoiding
raw symbol strings in Haxe: `ForgeryProtectionStrategy.exception` lowers to
`:exception`, and `only`/`except` entries are checked against real controller
actions.

For lower-level Rails parity, `@:railsFilter("before_action", {except:
["index"]})` and method metadata such as `@:beforeAction` remain available for
compatibility, but new RailsHx examples and docs should prefer `lifecycle`.

## Stores, Request, Response, And Status

Rails controller stores are typed facades over Rails runtime objects. `flash`
and `cookies()` store `String` values. `session()` takes typed
`SessionKey<T>` keys:

<!-- source: test/docs_diagnostics/app/shared/TodoSession.hx -->
```haxe
import rails.action_controller.SessionKey;

class TodoSession {
	public static inline final visitCount = SessionKey.int("visit_count");
	public static inline final lastPath = SessionKey.string("last_path");
}
```

In a controller action:

<!-- compile: action -->
```haxe
flash.notice("Todo queued");
var visits:Null<Int> = session().get(TodoSession.visitCount);
session().set(TodoSession.visitCount, (visits == null ? 0 : visits) + 1);
session().delete(TodoSession.lastPath);
cookies().delete("staleFilter");
```

Generated Ruby:

```ruby
self.flash()[:notice] = "Todo queued"
visits = self.session()[:visit_count]
self.session()[:visit_count] = (((visits == nil) ? 0 : visits) + 1)
self.session().delete(:last_path)
self.cookies().delete(:stale_filter)
```

Why the session needs typed keys: Rails keeps the session between requests
in a serialized form. The default `CookieStore` serializes it as JSON (the
cookie serializer is `:json` since `config.load_defaults 7.0`), so a value
that JSON cannot carry changes on the next request: a Haxe object or class
instance comes back as a `Hash` with `String` keys, a `Symbol` as a `String`.
In the request that stores the value it still looks right. The `SessionKey`
factories allow only value types that JSON keeps: `SessionKey.string`,
`int`, `float`, `bool`, and `stringArray`, `intArray`, `floatArray`,
`boolArray`. A Ruby `Integer` stays an `Integer` and a `Float` a `Float`; a
non-finite `Float` (`NaN`, the infinities) comes back as `null`, because
ActiveSupport writes it as `null`.

- The argument is the Rails name of the key, as Ruby code writes it:
  `SessionKey.int("user_id")` is `session[:user_id]`, so Rails-owned code
  reads the same entry. The macro accepts only a string literal of lowercase
  letters, digits, and underscores, and rejects the keys that Rails writes
  itself (`session_id`, `_csrf_token`, `flash`).
- `get` and `delete` return `Null<T>`; `set` takes a `T`. A wrong value type
  is a compile error (`String should be Int`<!-- error: session-value-type -->).
- A flash message other than `notice` and `alert` can have a declared name too:
  `static inline final warning = FlashKey.of("warning");`, then
  `flash.set(TodoFlash.warning, "...")`. A
  [request test](railshx-haxe-authored-testing-design.md#flash-session-and-cookies)
  reads the flash, the session and the cookies with the same keys.
- A cookie name can be declared in the same way:
  `static inline final filter = CookieKey.of("todo_filter");`, then
  `cookies().set(TodoCookies.filter, "open")`.
- Declare keys `static inline final`: Haxe copies each key into its uses, so no
  Ruby code holds it. A `static final` key works the same way in session
  calls, and its class keeps the name as a class-level `String`. A key passed
  through a variable or a parameter reaches Rails as that `String`, which
  Rails reads the same way, because session keys are strings.
- The Rails runtime test in `scripts/ci/action-controller-params-smoke.js`
  round-trips each value type through the encrypted JSON session cookie and
  checks the Ruby class of what comes back.

Earlier releases typed `session()` as `KeyValueStore<Dynamic>`, with `String`
keys. `session().get("lastTodoTitle")`, `set`, and `delete` still compile in
major 1, with a deprecation warning (`WDeprecated`), and emit the same Ruby:
a literal key such as `"lastTodoTitle"` becomes `:last_todo_title`. Note
that a typed key names the Rails key verbatim, so the typed form of that key
is `SessionKey.string("last_todo_title")`. Compile with
`-D reflaxe_ruby_strict_session_values` to make the `String` forms errors.

Request/response facades stay Rails-native:

<!-- compile: action -->
```haxe
var method = request.requestMethod();
var path = request.path();
var wantsJson = request.format().json();
var formatName = request.format().toString();
var acceptedFormats = request.accepts();
var negotiatedFormats = request.formats();
var preferredFormat = request.negotiateMime([Mime.html, Mime.json]);
var contentMimeType = request.contentMimeType();
var mediaType = request.mediaType();
request.setVariant([RequestVariantToken.phone]);
var wantsPhone = request.variant().phone();
var variantName = request.variant().toString();
var status = response.status();
```

Generated Ruby:

```ruby
method = self.request().request_method()
path = self.request().path()
wants_json = self.request().format().json?()
format_name = self.request().format().to_s()
accepted_formats = self.request().accepts()
negotiated_formats = self.request().formats()
preferred_format = self.request().negotiate_mime([Mime[:html], Mime[:json]])
content_mime_type = self.request().content_mime_type()
media_type = self.request().media_type()
self.request().variant = [:phone]
wants_phone = self.request().variant().phone?()
variant_name = self.request().variant().to_s()
status = self.response().status()
```

The Haxe `request.setVariant(...)` facade is mapped to Ruby's `variant=` writer.
The compiler prints that writer as an ordinary assignment so generated controller
code keeps the same shape a Rails author would write by hand.

`request.format()` returns `RequestFormat`, not `Dynamic`, so common MIME
checks such as `html()`, `json()`, `turboStream()`, `xml()`, and `any()` are
completed and type-checked while still lowering to Rails' normal MIME object.
`request.accepts()` and `request.formats()` return `Array<RequestFormat>`, and
`request.contentMimeType()` returns `Null<RequestFormat>`, so custom
negotiation can stay typed without stringly MIME checks. `request.negotiateMime`
takes ordered `Mime.*` tokens and returns `Null<RequestFormat>`, matching Rails'
`negotiate_mime` behavior without exposing raw MIME strings. `request.mediaType()`
is intentionally `Null<String>` because Rails exposes the media type as a
runtime string.
`request.variant()` follows the same rule for Rails variants: `phone()`,
`tablet()`, `desktop()`, and `nativeApp()` lower to the ordinary Rails
`phone?`/`tablet?`/`desktop?`/`native_app?` variant inquirer methods. Use
`request.setVariant([RequestVariantToken.phone])` when a controller needs to
select variants for template lookup; raw strings are rejected at compile time.

Use typed status tokens where Rails expects symbols:

<!-- compile: action -->
```haxe
render({json: attrs, status: Status.created});
head(Status.noContent);
```

Generated Ruby:

```ruby
self.render(json: attrs, status: :created)
self.head(:no_content)
```

Each `render({...})` field names what Rails accepts there, instead of
`Dynamic` (the types are in `rails.action_controller`):

| Field | Type | Accepts |
| --- | --- | --- |
| `json` | `RenderJson` | A structure, a list, or a plain value. Rails sends a `String` as JSON text that is already encoded. A model, which would send all its columns, and a value without a JSON form give a warning, or an error with `-D reflaxe_ruby_strict_json`. `asJson(todo, TodoJson)` makes a structure from a record. See the [JSON API Guide](railshx-json-guide.md). |
| `turboStream` | `TurboStreamBody` | One `TurboStream` action from `TurboStreams.*`, or an array of them. Hand-written markup, which Rails sends unescaped, is `TurboStream.unchecked(markup)`; a bare markup `String` still compiles with a deprecation warning, and is an error with `-D reflaxe_ruby_strict_turbo_streams`. |
| `layout` | `RenderLayout` | A typed `Layout` (`Template.layout(View)`, `Layout.named(...)`), a layout name, or a `Bool`. Other values raise `ArgumentError` in Rails, and fail the Haxe compile here. |
| `locals` | `RenderLocals` | An object. A hand-written `render({template: "path", locals: {...}})` warns that nothing checks the locals against the template; see below. |
| `status` | `Status` | A typed status token. |

Use `redirectTo("/path")` for location redirects and
`redirectToOptions({action: "index", status: Status.seeOther})` for Rails
option-hash redirects. Raw string status values are rejected; use `Status.*` or
`Status.named("custom_status")` at the typed boundary.

Use `sendFile(...)` and `sendData(...)` for Rails download responses:

<!-- compile: action -->
```haxe
sendFile("/tmp/todos.csv", {
	filename: "todos.csv",
	type: "text/csv",
	disposition: SendDisposition.attachment,
	status: Status.ok
});

sendData(csvBody, {
	filename: "todos.csv",
	type: "text/csv",
	disposition: SendDisposition.inlineContent,
	status: Status.ok
});
```

Generated Ruby remains ordinary Rails:

```ruby
self.send_file("/tmp/todos.csv", filename: "todos.csv", type: "text/csv", disposition: "attachment", status: :ok)
self.send_data(csv_body, filename: "todos.csv", type: "text/csv", disposition: "inline", status: :ok)
```

`SendDisposition.inlineContent` uses the Rails value `"inline"` while avoiding
Haxe's reserved `inline` keyword. Raw string statuses are rejected here too;
use `Status.*` or `Status.named(...)`.

Use `freshWhen(...)` and `stale(...)` for Rails conditional GET helpers:

<!-- compile: action -->
```haxe
freshWhen({etag: "todos-index"});
var cacheIsStale = stale({weakEtag: "todos-index", template: "controllers/todos/index"});
```

Generated Ruby remains ordinary Rails:

```ruby
self.fresh_when(etag: "todos-index")
cache_is_stale = self.stale?(weak_etag: "todos-index", template: "controllers/todos/index")
```

`FreshnessOptions` keeps the common ETag/template kwargs typed and lowers Haxe
camelCase fields such as `weakEtag` to Rails `weak_etag:`. Broader Rails
freshness shapes can be added as typed options instead of raw kwargs when the
compiler has enough evidence to validate them.

Rails `respond_to` blocks use the typed responder collector:

<!-- compile: action -->
```haxe
respondTo(function(format) {
	format.html(function() {
		redirectToOptions({action: "index"});
	});
	format.json(function() {
		render({json: attrs, status: Status.created});
	});
});
```

Generated Ruby remains ordinary Rails:

```ruby
self.respond_to() do |format|
  format.html() { self.redirect_to(action: "index") }
  format.json() { self.render(json: attrs, status: :created) }
end
```

The responder methods require blocks, so accidental calls such as
`format.json("bad")` fail during Haxe compilation instead of becoming a broken
Rails response branch.

## Rendering Typed Templates

`renderView` of `rails.macros.ControllerDsl` renders a view class:

```haxe
renderView(TodoIndexView, {todos: todos, todoCount: todos.length});

// With a status, for a form with errors. `layout` is a view class or `false`.
renderView(TodoIndexView, {todos: todos, todoCount: todos.length}, {
	status: Status.unprocessableEntity,
	layout: AdminLayoutView
});
```

`ViewMacro.renderTemplate(controller, Template.of(TodoIndexView), locals)` has
the same checks. Use it when the controller is not `this`.

Haxe checks the locals object before Rails runs. Generated Ruby is ordinary
Action View rendering:

```ruby
self.render(template: "controllers/todos/index", locals: {
  todos: todos,
  todo_count: todos.length
})
```

A local that the view does not declare is warning `RHX2009`, because the view
cannot read it. Remove it, or add it to the locals type of the view. Rails gives
the locals of a render to the layout too, so a local that the layout view of
`renderTemplateWithLayout` declares is not reported.
`-D reflaxe_ruby_strict_undeclared_locals` makes the warning an error, which
becomes the default in the next major release. A view without required locals
takes `{}`.

For existing ERB, use `Template.existing("path") : Template<TLocals>` from the
gradual-adoption guide. RailsHx should not overwrite Rails-owned ERB.

A hand-written `render({template: "todos/index", locals: {...}})` has no
`Template<TLocals>` to check the locals against, so Rails reports a missing
local only when the template renders. Earlier releases typed `locals` as
`Dynamic`. Such code still compiles in major 1, with a deprecation warning
(`WDeprecated`) that names `ViewMacro.renderTemplate`. Write
`RenderLocals.unchecked({...})` to keep the unchecked render on purpose, and
compile with `-D reflaxe_ruby_strict_render_locals` to make the implicit form
an error now. The generated Ruby is the same in every case.

## Dev And Test Flow

Use the todoapp as the executable controller reference:

```bash
npm run test:action-controller-params
npm run test:negative -- rails_params
npm run test:rails-integration
npm run test:rails-runtime
```

`npm run test:action-controller-params` compiles the focused controller fixture,
checks the generated Ruby shape, rejects invalid Haxe inputs, materializes a
minimal Rails app, syntax-checks it, and runs a Rails request test when the app
bundle is available. `npm run test:rails-integration` covers the larger todoapp
Rails app and the namespaced fixture app. `npm run test:rails-runtime` sets
`REQUIRE_RAILS=1` and makes missing Rails runtime dependencies fail instead of
skip.

For browser UX regression coverage:

```bash
npm run test:todoapp-playwright
```

## Design Rules

- Keep controller APIs Rails-shaped. Haxe improves type safety; it does not
  invent a Phoenix clone.
- Prefer generated field refs and typed template refs over strings.
- Use strings only for Rails concepts that are naturally string/symbol-based,
  and keep them inside macros that can fail at compile time where practical.
- Prefer typed facades over `Dynamic`; reserve `Dynamic` for Rails runtime
  objects whose shape is intentionally broad.
- Do not use raw `__ruby__` in app code. If Rails needs a special shape, add a
  typed std facade and compiler lowering, as `PermitSpec` does for nested strong
  params.
