# Why RubyHx

RubyHx is a typed way to author software for the Ruby ecosystem without
replacing its runtime. It supports two first-class directions: add Haxe
selectively to an existing Ruby system, or make Haxe/HHX the primary source
language and use Ruby mainly as the generated deployment target. The short
version is:

> **Write typed Haxe. Ship ordinary Ruby.**

RailsHx applies that model to Rails. Haxe and HHX provide the checked authoring
surface; the compiler emits normal Ruby, ERB, migrations, routes, and browser
JavaScript; Rails, Bundler, gems, and the deployment environment retain their
normal runtime responsibilities.

This document defines the product thesis and the claims the project can make.
It is intentionally more precise than marketing copy: a compelling pitch is
only durable when generated output, examples, compatibility policy, and CI can
keep proving it.

## The Product Thesis

Ruby is productive because it is expressive, cohesive, and supported by a rich
ecosystem. Its dynamic model is also a tradeoff in code where a team needs
strong refactoring guarantees, closed domain states, checked framework
metadata, or one implementation shared with a browser client.

RubyHx lets a team opt into those properties without moving the application to
a non-Ruby runtime or requiring Ruby to remain its main authoring language:

- Haxe supplies static types, inference, algebraic enums, pattern matching,
  macros, editor tooling, and multiple compilation targets. Closed states
  apply to Haxe domain code and, through `@:railsEnum` over a String-backed
  Haxe `enum abstract`, to ActiveRecord enum columns.
- RubyHx lowers that program to inspectable Ruby and models Ruby blocks,
  keywords, modules, mixins, patched receivers, exceptions, gems, and stdlib
  APIs through typed contracts.
- RailsHx moves Rails facts such as model fields, associations, params,
  templates, routes, migrations, and helper names into checked Haxe surfaces
  where practical, while emitting Rails-native artifacts.
- Haxe-first teams can keep nearly all owned application or library source in
  Haxe/HHX while using the Ruby runtime, Bundler, gems, Rails, and established
  deployment infrastructure.
- Existing Ruby remains callable from Haxe, and generated Haxe remains callable
  from Ruby. Adoption can therefore be component-by-component rather than a
  rewrite.

The product is not a new VM, a Ruby compatibility server, or a framework that
reimplements Rails. It is a compiler and typed authoring layer whose runtime
result stays in the Ruby ecosystem.

## Names And Ownership

- **`reflaxe.ruby`** is the compiler package and Haxe target.
- **RubyHx** names the framework-independent product surface: the compiler,
  Ruby std/runtime support, typed interop, and Ruby authoring APIs.
- **RailsHx** is the Rails layer built on that same compiler pipeline.
- **`hxruby`** is the Ruby gem/tooling namespace used for runtime helpers,
  generators, and Rails tasks.
- **HHX** is the typed markup syntax for Rails views. It is written inside
  Haxe source and compiles to ERB.
- **Genes** is the JavaScript generator that the RailsHx browser lane uses.
  RailsHx vendors upstream Genes `0.4.14`, which emits classic ES modules.

RubyHx must remain useful without Rails. RailsHx must remain Rails-native rather
than becoming a separate backend or application runtime.

## Two First-Class Starting Points

**Ruby-first adoption** starts with an existing Ruby or Rails system. A team can
compile one critical component from Haxe, wrap existing Ruby through typed
contracts, and migrate only where the extra guarantees repay the build step.

**Haxe-first authoring** starts with Haxe as the normal source language. A team
can build a Ruby library, CLI, or Rails application
with nearly all owned code in Haxe/HHX, then use generated Ruby artifacts with
the normal Ruby ecosystem. This is useful even for developers who do not enjoy
writing Ruby but want access to Ruby runtimes, gems, Rails, or deployment
platforms.

Haxe-first does not mean Ruby disappears. Generated output is Ruby, runtime
libraries and framework behavior remain Ruby-owned, and enough Ruby knowledge
to integrate gems, operate the application, and diagnose target-level failures
is still valuable. The promise is that writing Ruby can be uncommon in the
day-to-day authoring loop, not that the target ecosystem becomes invisible.

## The Value Proposition

| Need | RubyHx/RailsHx approach | What remains normal Ruby/Rails |
| --- | --- | --- |
| Add types where mistakes are expensive | Compile a selected service, domain module, library, or Rails feature from Haxe | Ruby callers invoke ordinary constants and methods |
| Prefer Haxe as the main language | Keep nearly all owned source in Haxe/HHX and generate Ruby libraries, CLIs, or Rails artifacts | Ruby runtimes, gems, Bundler, Rails, deployment, and target-level operations |
| Modernize gradually | Wrap existing Ruby, ERB, gems, RBS, YARD, routes, and schemas through checked contracts | Existing source stays Ruby-owned until deliberately migrated |
| Catch framework drift earlier | Generate typed field, route, template, params, association, and helper references | Rails remains authoritative for runtime behavior and final artifacts |
| Type server-rendered views | Author TSX-like HHX with typed locals, expressions, helpers, routes, fields, partials, and components | Rails still renders ordinary generated ERB through ActionView |
| Reduce stringly repetition | Derive names and contracts with macros and generators | Output uses familiar Rails names, symbols, paths, and calls |
| Share selected full-stack behavior | Compile portable Haxe types and logic to Ruby and JavaScript | Server-only Rails code and browser-only DOM code stay target-specific |
| Keep the ecosystem | Consume installed gems through typed externs or generated companion contracts | Bundler and the gems still own installation and runtime semantics |
| Use Ruby itself without untyped calls | Import supported `ruby.*` core and stdlib facades with completion and checked signatures | Native Ruby constants and libraries still own runtime behavior |
| Review and debug the result | Prefer direct, readable Ruby lowering and committed output snapshots | Ruby syntax checks, Rails tests, logs, and production tooling still apply |

The strongest positioning is not “Ruby is obsolete.” It is:

> RubyHx can be a better way to write the Ruby-bound parts of a system where
> types, compile-time framework checks, generated references, or cross-target
> reuse are worth more than the added build step.

That boundary may be one critical component, a new bounded context, a shared
domain package, a Rails engine, or an entire application. The rest can remain
Ruby, or Haxe can be the default for new owned source.

## What Goes Wrong In Plain Rails, And What RailsHx Catches

Rails is productive because it resolves names by convention at run time. A
column, a param key, a route helper, a partial path, and a template local are
all strings or symbols until the line runs. A test or a request finds a wrong
name. The compiler does not, because there is no compiler.

RailsHx keeps the conventions and checks the names. The examples below use
real source from [`examples/todoapp_rails`](../examples/todoapp_rails) and
[`examples/active_job`](../examples/active_job). The emitted code is quoted
from the committed snapshots under `test/snapshots/m1/`, which
`npm run test:snapshots` compares on every change.

The "plain Rails" lines show the usual hand-written form.
`npm run test:plain-rails-claims` checks how plain Rails fails, with the
verified Rails version. It does not check what a browser does, a foreign key
to a later table, or the params of a request test. Those are general knowledge.

### One schema fact, used everywhere

The model declares its columns once
([`models/Todo.hx`](../examples/todoapp_rails/src/models/Todo.hx)):

```haxe
@:railsModel("todos")
@:railsTimestamps
class Todo extends rails.active_record.Base<Todo> {
	@:railsColumn({index: true})
	public var title:String;

	@:railsColumn({defaultValue: false})
	public var isCompleted:Bool;

	@:railsColumn({index: true})
	public var userId:Int;

	@:belongsTo({optional: false, foreignKey: "userId", inverseOf: "todos"})
	public var user:rails.ActiveRecord.BelongsTo<User>;
}
```

A build macro generates `Todo.f.title`, `Todo.f.isCompleted`, and `Todo.a.user`
from those fields. Queries, forms, strong params, and request tests take these
references, so they cannot name a column that the model does not have.

### Query

Plain Rails:

```ruby
Todo.where(is_completed: false).where(user_id: user_id).order(priority: :desc).order(title: :asc).limit(10)
```

RailsHx
([`models/Todo.hx`](../examples/todoapp_rails/src/models/Todo.hx)):

```haxe
return Todo.incomplete()
	.where({userId: userId})
	.order(Todo.f.priority.desc())
	.order(Todo.f.title.asc())
	.limit(10);
```

Emitted Ruby:

```ruby
Todo.incomplete().where(user_id: user_id).order(priority: :desc).order(title: :asc).limit(10)
```

The emitted chain is the plain Rails chain. The Haxe source adds three checks:
the keys of `where` must be `Todo` columns, each value must have the column
type, and `order` accepts only references that belong to `Todo`.
The canonical API has no `where("raw sql")` overload; raw SQL is a named escape
hatch under the [SQL string policy](railshx-sql-string-policy.md).

### Strong params

Plain Rails:

```ruby
todo = user.todos.build(params.require(:todo).permit(:title, :priority, :notes))
```

RailsHx
([`TodosController.hx`](../examples/todoapp_rails/src/controllers/TodosController.hx)):

```haxe
var todo = user.todos.build(permit(Todo, [title, priority, notes]));
```

Emitted Ruby:

```ruby
todo = user.todos.build(self.params().require("todo").permit([:title, :priority, :notes]))
```

In plain Rails, a typo in the permit list does not fail. Rails filters out the
key that is not permitted, and the value is missing later. In RailsHx the list
can hold only the attributes of the named model, so a typo or a field of
another model stops the compile.

### Form

RailsHx
([`views/TodoFormView.hx`](../examples/todoapp_rails/src/views/TodoFormView.hx),
trimmed):

```haxe
return <form_with model=${todo} url=${Routes.todosPath()} local class=${TodoHooks.formClass}>
	<field_label name=${Todo.f.title}>What should ship next?</field_label>
	<text_field name=${Todo.f.title} placeholder="Write the HHX form DSL" required />
	<field_errors name=${Todo.f.title} class="field-error" aria-live="polite" />
	<submit type="submit">Add task</submit>
</form_with>;
```

Emitted ERB (`app/views/todos/_typed_form.html.erb`, trimmed):

```erb
<%= form_with url: todos_path(), scope: :todo, local: true, class: "todo-form" do |form| %>
	<%= form.label :title, "What should ship next?" %>
	<%= form.search_field :title, placeholder: "Write the HHX form DSL", required: true %>
	<%= form.submit "Add task", type: "submit" %>
<% end %>
```

The form, the permit list, and the request test all take the field from
`Todo.f.title`. In plain Rails these are three separate `:title` symbols in
three files.

### Routes

RailsHx
([`routes/AppRoutes.hx`](../examples/todoapp_rails/src/routes/AppRoutes.hx),
trimmed):

```haxe
@:railsRoutes
class AppRoutes {
	static final routes = {
		root(to(TodosController, index));
		resources(Todo, TodosController, {only: [index, create]}, {
			member({
				patch("complete", to(TodosController, complete));
			});
		});
	};
}
```

Emitted `config/routes.rb` (trimmed):

```ruby
root "todos#index"
resources :todos, only: [:index, :create] do
  member do
    patch "complete", to: "todos#complete"
  end
end
```

`to(TodosController, complete)` must name a real action. Rails still names the
route helpers: RailsHx runs `rails routes` and generates typed externs such as
`Routes.completeTodoPath(id)` from that output, so a missing helper or a
missing `id` argument fails the compile.

### Migration

RailsHx
([`migrations/UpdateTodos.hx`](../examples/todoapp_rails/src/migrations/UpdateTodos.hx),
trimmed):

```haxe
AddColumnIfNotExists("todos", "priority", IntegerColumn({nullable: false, defaultValue: 0})),
AddIndex("todos", "priority", {unique: false, name: "index_todos_on_priority"}),
```

Emitted `db/migrate/20260101000001_update_todos.rb` (trimmed):

```ruby
add_column :todos, :priority, :integer, null: false, default: 0, if_not_exists: true
add_index :todos, :priority, name: "index_todos_on_priority"
```

The compiler checks each operation against the model metadata named in
`knownModels` and against earlier operations in the same migration. Rails
still runs the migration with `bin/rails db:migrate`. Table and column names in
migration operations are strings today; the check is what makes them safe.

### Job

RailsHx
([`jobs/SendWelcomeEmailJob.hx`](../examples/active_job/jobs/SendWelcomeEmailJob.hx),
trimmed):

```haxe
@:railsJob
class SendWelcomeEmailJob extends rails.active_job.Base {
	static final lifecycle = {
		queueAs("mailers");
		retryOn(StandardError, {waitSeconds: 5, attempts: 3});
	}

	public function perform(userId:Int, email:String):Void { /* ... */ }
}

// A caller:
SendWelcomeEmailJob.performLater(42, "reader@example.test");
```

Emitted Ruby (trimmed):

```ruby
class SendWelcomeEmailJob < ActiveJob::Base
  queue_as :mailers
  retry_on StandardError, wait: 5.seconds, attempts: 3
  def perform(user_id, email)
```

A macro generates `performLater` and `performNow` with the argument types of
`perform`. Plain Ruby does not check job arguments when the job is enqueued.

### Test

RailsHx
([`TodosHaxeRequestTest.hx`](../examples/todoapp_rails/src/test_haxe/controllers/TodosHaxeRequestTest.hx),
trimmed):

```haxe
static var user:User;

setup(() -> {
	user = User.create({name: "Haxe Request User", role: Member});
	IntegrationHelpers.signIn(UserAuth.scope, user);
});

test("signed-in users can view their board", () -> {
	assertNoDifference(() -> Todo.count(), () -> {
		get(Routes.todosPath());
		assertResponse(Status.ok);
	});
});
```

Emitted Minitest (trimmed):

```ruby
class TodosHaxeRequestTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  setup do
    @user = User.create(name: "Haxe Request User", role: "member")
    sign_in(@user, scope: :user)
  end
  test "signed-in users can view their board" do
    assert_no_difference(-> { Todo.count() }) do
      get(self.todos_path())
      assert_response(:ok)
    end
```

The test reuses the route helpers, model fields, and auth scope of the
application. Hand-written Ruby tests stay valid; both kinds run under
`bin/rails test`.

### Rails runtime error → RailsHx compile error

Every message in the right-hand column is real compiler output.
`npm run test:docs-diagnostics` makes each mistake, compiles it, and fails when
the message in this table is no longer what the compiler prints. Long type
names are shortened with `…`; nothing else is changed. The "Source" column says
where the failing input comes from:

- **Edit** means the named todoapp file with only the described edit, compiled
  with the command below.
- **Fixture** means a committed file.
- **Gate** means that a CI script builds the failing input and asserts the
  message.

```bash
haxe -D ruby_output=out/probe -D reflaxe_runtime -D reflaxe_ruby_rails \
  -cp src -cp examples/todoapp_rails/src -cp vendor/reflaxe/src \
  --macro "reflaxe.ruby.CompilerBootstrap.Start()" \
  --macro "reflaxe.ruby.CompilerInit.Start()" \
  --macro 'reflaxe.ruby.AppSources.include("examples/todoapp_rails/src", ["client", "e2e_haxe", "tools"])'
```

| Mistake | Plain Rails | RailsHx compile error | Source |
| --- | --- | --- | --- |
| Column typo in `where` | `ActiveRecord::StatementInvalid` when the query runs | `{ isCompletd : Bool } has extra field isCompletd`<!-- error: where-column-typo --> | Edit: `isCompleted` → `isCompletd` in `TodosController.index` |
| Wrong value type in `where` | Rails casts the value; no error | `String should be Null<Bool>`<!-- error: where-value-type --> | Edit: `isCompleted: "yes"` |
| `order` by a field of another model | `StatementInvalid` when the query runs | `models.User should be models.Todo`<!-- error: order-other-model --> … `want: rails.active_record.Order<models.Todo>` | Edit: `.order(User.f.name.asc())` on a `Todo` relation |
| Permit an attribute that the model does not have | The key is filtered out; no error | `permit: Todo has no attribute "titel". Did you mean "title"?`<!-- error: permit-attribute-typo --> | Edit: `permit(Todo, [titel, …])` in `TodosController`. Gate: `test:negative` |
| Unknown field in a form tag | `form_with` posts a wrong param name; no error | `{ userId : …, title : …, notes : …, isCompleted : …, id : … } has no field titel`<!-- error: form-field-typo --> | Edit: `<text_field name=${Todo.f.titel}>` in `TodoFormView` |
| Typo in a template local | `NameError` when the template renders | `Unknown identifier : currentUserNam`<!-- error: template-local-typo --> | Edit: `${currentUserNam}` in `TodoFormView` |
| Wrong closing tag | ERB renders it; the browser repairs the HTML | `Mismatched closing tag: expected </p> but found </div>`<!-- error: closing-tag --> | Edit: `</p>` → `</div>` in `TodoFormView` |
| Partial called without a required local | `NameError` when the partial renders | `Object requires field todos`<!-- error: partial-local-missing --> | Edit: `locals=${{items: todos}}` in `TodoIndexView` |
| Render without a required local | `NameError` when the template renders | `renderView locals do not match the Template<TLocals> contract.`<!-- error: render-local-missing --> | Edit: remove `chatMessages` in `TodosController`. Gate: `test:negative` |
| Route to a missing action | `AbstractController::ActionNotFound` at request time | `to references missing controller action "completeAll".`<!-- error: route-action-missing --> | Edit in `AppRoutes`. Gate: `test:routes-dsl` |
| `only:` names a missing action | The route exists; the request fails | `resources only references missing controller action "destroy".`<!-- error: resources-only-missing --> | Edit: `only: [index, destroy]` in `AppRoutes` |
| Missing route helper | `NoMethodError` or `NameError` when the line runs | `Class<routes.Routes> has no field missingPath`<!-- error: route-helper-missing --> | Edit: `Routes.missingPath()`. Gate: `test:negative` |
| Route helper without its `id` | `ActionController::UrlGenerationError` | `Not enough arguments, expected id:rails.routing.RouteParam`<!-- error: route-helper-id --> | Edit: `Routes.completeTodoPath()` |
| `before_action` names a missing method | `NoMethodError` at request time | `before_action references missing controller method "loadTodoo".`<!-- error: before-action-missing --> | Edit: `beforeAction(loadTodoo)` |
| Typo in a status name | An error when the action renders | `Abstract<rails.action_controller.Status> has no field unprocesableEntity (Suggestion: unprocessableEntity)`<!-- error: status-typo --> | Edit: `Status.unprocesableEntity` |
| Index on a missing column | `db:migrate` fails | `@:railsMigration AddIndex column references unknown column "missing_title" on table "todos". Add/update known model metadata or list the table in externalTables if Rails owns it.`<!-- error: index-column-missing --> | Edit in `UpdateTodos`. Gate: `test:negative` |
| Foreign key to a table created later | `db:migrate` fails on a database that enforces the key | `@:railsMigration foreign key target table "users" is created by migrations.BadCreateUsersLater at 20260101000008, after migrations.BadCreateTodosFirst at 20260101000007. Move the foreign key to a later migration or adjust timestamps.`<!-- error: foreign-key-order --> | Fixture: `test/fixtures/negative/rails_migrations/foreign_key_before_table`. Gate: `test:negative` |
| Wrong job argument type | No check; the job fails or misbehaves in the worker | `String should be Int`<!-- error: job-argument-type --> … `For function argument 'userId'` | Gate: `test:active-job` (same shape) |
| Unknown field in request-test params | The test posts a key that the app ignores | `params field "titel" is not a column or an external attribute of Todo.`<!-- error: request-params-field --> | Edit in `TodosHaxeRequestTest`. Gate: `test:negative` |
| Turbo Stream target id not in the view | The browser ignores the stream action | `@:railsDomTargets could not find static id="missing-room-rows" in this HHX view.`<!-- error: stream-target-not-in-view --> | Fixture: `test/hotwire_contract/invalid/hhx_missing`. Gate: `test:hotwire-contract` |
| Reference to a missing Rails-owned ERB file | `ActionView::MissingTemplate` at render time | `StreamTarget.existing could not find Rails ERB template "rooms/missing" under app/views or rails/app/views.`<!-- error: stream-erb-missing --> | Fixture: `test/hotwire_contract/invalid/erb_missing`. Gate: `test:hotwire-contract` |
| `switch` that omits an enum case | `case/in` raises `NoMatchingPatternError` at run time | `Unmatched patterns: Refunded`<!-- error: order-state-missing --> | A three-case Haxe enum with a two-case `switch` (plain Haxe typing) |

Limits of this table:

- Some errors come with extra lines. A `where` typo prints the useful line
  inside about eight lines of overload-resolution context.
- Some are plain Haxe type errors with no Rails hint, for example the missing
  route helper. The fix (regenerate the route externs) is not in the message.
- Association options that name another model (`inverseOf`, `source`, a
  has-many `foreignKey`) are checked only when the target is a RailsHx model.
  A target declared as an `extern` Rails-owned model is accepted as written.
- A model enum column can be backed by a String-backed Haxe `enum abstract`
  (`@:railsEnum`), which gives typed criteria and an exhaustive `switch`. An
  algebraic Haxe enum with arguments cannot back a column.

## Why Haxe Fits The Job

Haxe is statically typed, but it does not require every local expression to be
ceremonially annotated. Inference, structural anonymous records, first-class
functions, closures, properties, module-level declarations, algebraic enums,
and pattern matching support compact and expressive code. Macros can turn
checked application facts into generated references and diagnostics instead of
asking authors to repeat strings.

That does not make Haxe “Ruby with types,” and RubyHx should not pretend the
languages are identical. The useful affinity is at the programming-model level:

- both support an expressive object-oriented and functional blend rather than
  forcing one style;
- Haxe functions and closures map naturally onto Ruby callables, while
  `@:rubyBlockArg` preserves native Ruby block APIs where a block is the real
  ABI;
- typed keyword, rest, module, mixin, concern, and patched-receiver contracts
  let Haxe describe Ruby-shaped APIs without turning them into untyped calls;
- Haxe enums and pattern matching give closed domain states a concise form that
  generated Ruby can still represent clearly;
- the `ruby_first` profile chooses Ruby/Rails conventions when they conflict
  with portable Haxe semantics, while `portable` preserves Haxe behavior.

Compared with introducing TypeScript only at the browser edge, Haxe can cover
both sides of a selected boundary. The reason is not that JavaScript lacks
functions or that Ruby and JavaScript cannot share schemas. They can. The
additional capability is compiling the same suitable implementation source to
both Ruby and JavaScript when keeping behavior aligned is valuable.

## Typed Views Without A New View Runtime

RailsHx views use HHX, a TSX-like markup syntax embedded in valid Haxe. The
analogy is about authoring and tooling: markup and expressions live together in
one typed source file. The runtime model remains Rails. The compiler emits
ordinary `.html.erb`, and ActionView still owns escaping, helpers, partials,
layouts, rendering, caching, and request behavior.

This moves several common view failures earlier:

- malformed HHX structure and invalid Haxe syntax fail in the parser;
- embedded expressions, branch conditions, loop values, and typed locals fail
  during Haxe type checking;
- supported Rails helper tags validate argument types;
- typed template, route, model-field, params-field, and component references
  catch many rename and composition mistakes. `Template.of(TodoListView)`
  carries the locals type that the view declares, so wrong locals fail at the
  call;
- editors can complete and refactor locals, model values, helpers, components,
  and shared hooks instead of treating an ERB body as loosely connected text.

Standard Rails ERB does not combine all of those checks in one static language
contract. Ruby and Rails have useful template parsers, linters, tests, and
third-party typing tools, but HHX can check the markup structure and the typed
Haxe expressions that produce it in the same compile.

HHX is still server-rendered Rails, not a virtual DOM or hydration framework.
It can therefore improve view authoring without adding a browser rendering
runtime or preventing Ruby-owned helpers and partials from participating.
Browser tests remain necessary for HTML semantics, accessibility, CSS, Turbo,
and runtime data that compilation cannot prove. See
[Typed Views And HHX](railshx-typed-views.md) for the exact guarantees and
limits.

## One Language On Both Sides Of The Wire

A Rails app with TypeScript has two type systems that meet at strings: DOM
ids, data attributes, stream names, channel names, param keys, and JSON
shapes. RailsHx lets one Haxe module own those names. In the todoapp, the same
`TodoHooks.formClass` is used by the HHX view that renders the form, by the
browser module that binds it, and by the generated constants that the
Playwright suite imports. Rename it once, and all of them compile again or
fail to compile.

The output stays ordinary. The view emits ERB with `class: "todo-form"`. The
browser module emits `querySelector("." + "todo-form")`. There is no client
framework, no hydration, and no bundler: Genes emits split ES modules that
Rails serves through importmap and Propshaft.

One declaration, three consumers
([`shared/ChatRoomHooks.hx`](../examples/todoapp_rails/src/shared/ChatRoomHooks.hx),
trimmed):

<!-- source: examples/todoapp_rails/src/shared/ChatRoomHooks.hx -->
```haxe
@:hotwireHooks
class ChatRoomHooks {
	static final stream:ChatRoomStream = "todoapp:chat";
	static final target:DomId = TodoHooks.chatListId;
	static final ready:Selector = ".chat-panel turbo-cable-stream-source[connected]";
}
```

<!-- source: examples/todoapp_rails/src/views/ChatPanelView.hx examples/todoapp_rails/src/controllers/ChatMessagesController.hx examples/todoapp_rails/src/e2e_haxe/TodoappBrowserSpec.hx -->
```haxe
// views/ChatPanelView.hx (HHX, compiled to ERB)
<turbo_stream_from stream=${ChatRoomContract.streamName()} />

// controllers/ChatMessagesController.hx (compiled to Ruby)
TurboStreams.broadcastPrependTo(ChatRoomContract.streamName(), ChatRoomContract.streamTarget(), ChatRoomContract.rowTemplate(),
	ChatRoomContract.messageLocals(message));

// e2e_haxe/TodoappBrowserSpec.hx (compiled to a Playwright spec)
await(PW.see(page.locator(ChatRoomHooks.readySelector())).toBeVisible());
```

What ships:

```erb
<%= turbo_stream_from "todoapp:chat" %>
```

```ruby
Turbo::StreamsChannel.broadcast_prepend_to("todoapp:chat", target: "railshx-chat-list", partial: "todos/chat_message", locals: {message: message})
```

```javascript
page.locator(".chat-panel turbo-cable-stream-source[connected]")
```

| Concern | Rails + TypeScript (general knowledge) | RailsHx + Genes | Evidence |
| --- | --- | --- | --- |
| DOM hooks in the view, the client code, and the browser test | A copy of each string in each layer | One typed constant. A rename, an unknown hook, or a `DomId` passed where a `CssClass` is expected fails the compile. | `npm run test:todoapp-rails`, `npm run test:todoapp-playwright` |
| Stream name, target, and partial locals | Convention | `@:hotwireContract` generates the three accessors from one declaration | `npm run test:hotwire-contract`, `npm run test:turbo-streams` |
| ActionCable params and payload | Hand-written TypeScript types that mirror Ruby | Client subscribe and perform types derive from the server channel | `npm run test:action-cable` (compile and negative tests; not run in a browser) |
| Validation and serialization | Written twice, or shared as a schema only | The same source compiled to Ruby and JavaScript, byte-identical on seven vectors | `npm run test:full-stack-shared-behavior` |
| Async browser code | TypeScript toolchain plus a bundler | `@:async` and `await` become native ES modules; no bundler | `npm run test:examples-compile`, `npm run test:todoapp-playwright` |
| Browser tests | TypeScript Playwright | TypeScript Playwright with generated hook constants, or Haxe-authored Playwright | `npm run test:haxe-playwright`, `npm run test:todoapp-playwright` |

Two of those compile errors, as printed:

<!-- error: hook-kind hook-typo -->
```text
shared.DomId should be shared.CssClass
Class<shared.TodoHooks> has no field nopeClass (Suggestion: formClass)
```

Both come from one-line edits of todoapp source: `TodoHooks.classSelector(TodoHooks.chatListId)`
in `ChatPanelView`, and `class=${TodoHooks.nopeClass}` in `TodoFormView`.

Limits to keep next to this claim:

- The hook types accept raw string literals. `classSelector("typo-class")`
  compiles, and an HHX `class=` attribute accepts any string-like hook. The
  honest claim is "renames and kind mix-ups in typed positions fail at compile
  time", not "selectors cannot drift".
- The todoapp shares names, contracts, and the rule for a todo title
  (`shared/TodoRules.hx`). A Rails test and a browser test prove that both
  sides give the same message. The todoapp does not share serialization
  between server and browser; `examples/shared_domain` owns that proof.
- The typed ActionCable client is compile-checked. No browser test runs it.
  The todoapp uses `<turbo_stream_from>`, which the browser lane does run.
- The Haxe-authored Playwright lane is small: one Haxe test beside fourteen
  TypeScript tests in the todoapp.
- RailsHx uses a vendored upstream Genes `0.4.14`. It emits classic ES
  modules. It does not emit TypeScript, type declarations, or React
  components.
- The production lane precompiles assets and checks the release archive. It
  does not drive a browser in production mode.

## Full-Stack Sharing Without A Shared-Code Trap

Ruby/JavaScript applications commonly share OpenAPI, JSON Schema, GraphQL, or
generated client contracts. Those approaches are useful and remain valid with
RailsHx. They primarily share a protocol; they do not normally let ordinary
Ruby implementation source become browser JavaScript.

Haxe can share selected source across the Ruby and JavaScript targets. The
maintained [`shared_domain`](../examples/shared_domain) example is the current
substantive proof: one typed todo-draft module owns normalization, validation,
closed error data, and deterministic serialization, and seven common vectors
must produce byte-identical generated Ruby and JavaScript output. The canonical
todo application separately proves that Haxe-authored server and browser code
can coexist in a normal Rails production build.

That evidence supports selected deterministic behavior; it does not prove that
arbitrary application code, Rails persistence, or browser behavior is
isomorphic. Additional domain enums, payloads, state transitions, or formatting
rules need their own two-target vectors before they widen the maintained claim.

The canonical RailsHx browser lane uses the Haxe JavaScript target with Genes
installed as its custom emitter. RailsHx vendors upstream Genes `0.4.14`,
which produces readable classic ES modules for Rails importmap/Propshaft
instead of the stock Haxe emitter's flattened output. It does not emit
TypeScript. This
client build is separate from Reflaxe.Ruby and optional for Ruby-only programs.
See [Client JavaScript And Genes](railshx-client-javascript.md).

The boundary should stay deliberate:

- share deterministic domain behavior with a real two-target contract such as
  [`shared_domain`](../examples/shared_domain);
- keep database, Rails lifecycle, filesystem, secrets, and other server-only
  concerns in Ruby-target modules;
- keep DOM, browser lifecycle, and client-library concerns in JavaScript-target
  modules;
- use wire schemas when sharing a contract is clearer than sharing an
  implementation;
- test both compiled targets instead of assuming portable source guarantees
  identical runtime behavior.

“One language where it helps” is the benefit. “Everything must be isomorphic”
is not the goal.

## Compared With Typed Ruby And With Rails Plus TypeScript

This section is general background about other tools. It is not evidence from
this repository, and those tools change. Check their current documentation
before you decide.

**Sorbet, RBS with Steep, and Tapioca** add types to the Ruby you already
have. You annotate methods with signatures, and Tapioca generates signatures
for many Rails DSL methods. This is a real and mature option, and it needs no
second language.

| Question | Typed Ruby (Sorbet, RBS, Tapioca) | Rails plus TypeScript | RubyHx and RailsHx |
| --- | --- | --- | --- |
| What do you write? | Ruby plus signatures | Ruby on the server, TypeScript in the browser | Haxe and HHX; Ruby where you choose |
| Does it need a compile step for the server? | No. The checker runs beside Ruby. | No | Yes |
| Are ERB bodies and partial locals type-checked? | Not as part of the Ruby type check, as far as we know | No | Yes, for HHX views; see the limits above |
| Are permit lists, forms, and migrations checked against the model columns? | Not in general | No | Yes, for the supported APIs |
| Exhaustive sum types | Limited (sealed classes and enums with checked `case`) | Yes, in the browser code | Yes, in Haxe code |
| Can server and browser share source? | No | No; they share schemas or generated clients | Yes, for selected portable code |
| Size of the community and tooling | Large | Very large | Small |

The honest reverse statement:

- If your main need is signatures on existing Ruby, typed Ruby gets you there
  with less change. It annotates the code you have. RubyHx asks you to write
  new source in another language.
- If your browser code is a large application of its own, TypeScript has far
  more libraries, tools, and people. RailsHx browser code targets progressive
  enhancement around Rails and Hotwire, not a single-page application.
- These options combine. A Rails app can keep Sorbet or RBS on its Ruby, keep
  TypeScript in the browser, and add RailsHx only for one bounded context.
  RailsHx-generated Ruby does not carry Sorbet or RBS signatures today.

What Haxe adds that the other two do not: macros that run compile-time checks
inside the language, typed markup for server-rendered views, algebraic enums,
and one language for server code, browser code, and tests.

## Built For Coding Agents

A coding agent that writes Rails works from memory of names: a column, a
route helper, a partial path, a local. In plain Rails a wrong name fails when
the line runs, if a test reaches it. In RailsHx the supported cases fail when
the code compiles, with the file and the character range.

### What holds today

- **Names come from generated references.** `Todo.f.title`,
  `Routes.todosPath()`, `Template.of(TodoListView)`, and
  `ChatRoomContract.streamName()` exist only if the model field, the route,
  the view class, and the contract exist. An invented name does not compile.
- **Missing things fail closed.** A missing template file, a missing DOM id,
  an unknown column in a migration, or a statement that the template compiler
  would drop stops the build. These are real messages from the compiler:

  <!-- error: index-column-missing foreign-key-order stream-erb-missing stream-target-not-in-view view-statement route-action-missing job-argument-type -->
  ```text
  @:railsMigration AddIndex column references unknown column "missing_title" on table "todos". Add/update known model metadata or list the table in externalTables if Rails owns it.
  @:railsMigration foreign key target table "users" is created by migrations.BadCreateUsersLater at 20260101000008, after migrations.BadCreateTodosFirst at 20260101000007. Move the foreign key to a later migration or adjust timestamps.
  StreamTarget.existing could not find Rails ERB template "rooms/missing" under app/views or rails/app/views.
  @:railsDomTargets could not find static id="missing-room-rows" in this HHX view.
  @:railsTemplateAst method body must be a single `return` of HHX markup. This statement would be dropped from the generated ERB, so the template could not see its result. Inline the expression into the markup, pass the value as a typed local, or move it to a static view helper.
  to references missing controller action "completeAll".
  String should be Int
  ... For function argument 'userId'
  ```

  The best of them say what is wrong, why, and how to fix it. The table in
  [What Goes Wrong In Plain Rails](#what-goes-wrong-in-plain-rails-and-what-railshx-catches)
  names the source of each message.
- **One check command.** `bundle exec rake hxruby:check` compiles the Haxe
  source and syntax-checks the generated Ruby. `bundle exec rake hxruby:doctor`
  reports the toolchain and the ownership manifest without changing files.
- **The output can be reviewed.** Generated Rails files are Rails-shaped, and
  they carry a `Generated by` header. A reviewer, human or agent, can read the
  Ruby that will run.
- **Generators are deterministic first.** Adoption and gem-layer generators
  read schemas, routes, RBS, YARD, and Ruby source mechanically. Language-model
  output is advisory: it must still compile and pass the same gates. See
  [Gem Layers](railshx-gem-layers.md).
- **The app carries its own instructions.** `hxruby:gen:app` writes an
  `AGENTS.md` into the generated application
  (`npm run test:rails-app-generator` asserts it).

### The hypothesis

We expect an agent to finish Rails tasks with fewer wrong-name failures and
fewer repair cycles when the compiler rejects wrong names in seconds. This is
a hypothesis. This repository has no measurement of agent results against a
plain Rails app.

### Known costs

- Language models have seen much less Haxe than Ruby. Expect more syntax slips
  in Haxe, and give the agent the rules in
  [Agent Workflow](agent-workflow.md).
- `hxruby:check FORMAT=json` gives diagnostics as data, but only a first set
  has a stable code. See [Diagnostic Codes](diagnostic-codes.md) and
  [Diagnostic Examples](diagnostic-examples.md).
- Some failures are plain Haxe type errors. The `hxruby:*` Rake tasks add a
  Rails hint after the known ones, also in `hxruby:watch` and `hxruby:dev`.
  An error with an unknown shape gets no hint.
- A server backtrace has a line and no column. Some generated lines, such as
  model declarations, have no Haxe line. See [Debugging](debugging.md).
- A compile takes seconds, not milliseconds. See [Performance](performance.md).
- No setting rejects `Dynamic` or `cast` in application code. The reference
  app avoids them by convention.

## What Ordinary Ruby Output Means

The compiler output is Ruby source that Ruby tools can parse and execute. The
compiler should prefer native constructs such as classes, modules, methods,
blocks, keywords, arrays, hashes, exceptions, `require`, Rails declarations,
and direct receiver calls when they preserve the selected profile contract.
Generated Rails artifacts should look recognizable to a Rails developer and
remain consumable by Ruby-owned code.

Recognizable does not mean identical to hand-written code. The generated
`todo.rb` of the reference app is an ordinary `ApplicationRecord` subclass with
`belongs_to`, `validates`, and `before_validation`. It also has methods
defined with empty parentheses, `if (self.title != nil)`, an explicit
`return`, and `# haxe column` comments. The accurate words are "readable and
Rails-shaped".

“Ordinary Ruby” does not promise zero support code in every program. Some Haxe
semantics need small, versioned `hxruby` helpers. Those helpers are explicit,
packaged, tested, and subject to the same compatibility and security gates as
the compiler. There is no alternate application runtime hidden underneath the
generated Ruby.

The amount of support code differs by target shape. Rails output is lean.
Pure-Ruby output still carries more: a one-line hello world emits its `Main`
class, Haxe standard-library shell files, and a loader, and `Main` carries
`__hx_name` and `__hx_fields` reflection methods. Lead with the Rails output
when you show the project, and say this plainly when you show pure Ruby.

Readable generation matters for more than aesthetics. It supports code review,
Ruby syntax validation, Rails autoloading, runtime diagnosis, gradual adoption,
and trust from a team that still owns the deployed Ruby system. Exact generated
shape is therefore covered by snapshots, with runtime and browser tests proving
the seams that snapshots cannot.

## Adoption Modes

### Typed island in a Ruby application

Start with a high-change or correctness-sensitive component. Export a normal
Ruby constant and typed callable ABI, keep its callers in Ruby, and expand only
if the boundary proves useful.

### Typed consumer of existing Ruby

Keep existing services and gems in Ruby. Describe their public surface with
externs, extension contracts, RBS/YARD-backed adoption, or conservative
generated gem contracts. Ruby and Bundler remain the source of truth.

### Rails feature or bounded context

Own selected models, controllers, routes, migrations, and HHX views in Haxe.
Generate Rails-native files under explicit ownership rules and let the rest of
the application remain Rails-owned.

### Haxe-first Ruby library or CLI

Use Haxe as the source of truth for nearly all owned library and CLI code. Treat
generated Ruby as the deployable artifact, consume Ruby libraries through typed
contracts, and keep Ruby-specific adapters at explicit edges. Services and other
framework-independent application shapes can use the same compiler foundations,
but are not yet maintained reference workflows. Rails is optional in this mode.

A library that other Ruby code requires should set
`-D reflaxe_ruby_namespace_root=MyLib` and `-D reflaxe_ruby_prune_type_shells`.
The default output declares the Haxe standard types as top-level Ruby
constants (`Std`, `Sys`, `Type`, `Haxe`, `Ruby`), which a host application
would inherit. With the root, the library defines one module and keeps its
own copy of the runtime below it. See
[Output Namespace](getting-started.md#output-namespace).

### Greenfield RailsHx application

Use Haxe/HHX as the default source of truth, generated Rails files as build
artifacts, and the normal Rails runtime for migrations, tests, autoloading,
assets, jobs, mail, storage, and deployment.

### Shared server/browser package

Extract only the payloads and pure behavior that genuinely belong on both
targets. Compile them in both server and client gates and keep target-specific
adapters at the edges.

These modes can coexist. A team does not need to decide between “all Ruby” and
“all Haxe” before receiving value.

## Trade-Offs And When Not To Use It

RubyHx adds a compiler and a build pipeline. These are the costs, stated as
facts.

- **Build step.** Every change to Haxe source needs a compile before Rails
  sees it. One local sample of the reference app took 6 to 10 seconds for a
  direct compile. The dev watchers keep a managed `haxe --wait` server, so a
  rebuild after an edit took about 2 to 4 seconds under heavy machine load;
  one-shot builds, tests and CI stay direct. See
  [Development Loop](railshx-development-loop.md) and
  [Performance](performance.md).
- **A second language.** The team must learn enough Haxe to own the source.
  Haxe has no open classes and no `method_missing`, and a DSL must be valid
  Haxe before a macro can read it. You still need Ruby, because the output,
  the gems, and the backtraces are Ruby.
- **Debugging.** Compile errors point to Haxe or HHX. Server backtraces
  point to generated Ruby or ERB. In development and in tests Rails also shows
  the Haxe line; for a production log, `hxruby:trace` adds it. `haxe.Exception.stack` is empty on Ruby. Browser
  code has source maps back to Haxe. See [Debugging](debugging.md).
- **Metaprogramming-heavy gems.** A gem needs a typed contract before Haxe can
  call it with checks: an extern, an RBS- or YARD-backed adoption, or a named
  unchecked escape. Devise has a companion layer (DeviseHx). Most gems do not.
  Some highly dynamic code stays clearer in Ruby.
- **Support code in the output.** Rails output is lean: the reference app
  emits 17 Ruby files and 13 ERB files from its server compile, with one
  runtime helper file. Pure-Ruby output is heavier: a one-line hello world
  emits its `Main` class plus Haxe standard-library shell files and a loader.
  The `hxruby` runtime helpers are about 1,470 lines of Ruby.
- **Generated code is not hand-written code.** It is readable and
  Rails-shaped, but you will see explicit `self.`, `return`, method
  parentheses, and `# haxe column` comments in models.
- **Verified platform.** CI verifies Ubuntu 24.04 on x86_64, MRI Ruby 3.3,
  3.4, and 4.0, Rails 8.1.4.1, SQLite, and Chromium. Development on macOS
  works in practice, but no CI lane proves it. Migrations are also verified on
  PostgreSQL 17 and MySQL 8.4; the rest of RailsHx is unverified on them.
  Windows and ARM Linux are unverified. See the
  [Compatibility Matrix](compatibility-matrix.md).
- **Haxe version.** Haxe `4.3.7` only. Haxe 5 is not supported, and there is
  no published plan for it.
- **Distribution and ecosystem.** Packages are GitHub Release assets only.
  They are not on RubyGems.org or the Haxelib registry. The project has one
  maintainer. Haxe has far fewer libraries and answered questions than Ruby.
- **Licence.** The compiler is GPL-3.0-only. The licence terms for generated
  output and for the `hxruby` runtime files copied into it are not yet stated
  (`haxe_ruby-z3lb.8`). If that question matters to you, wait for the answer.

The project does not promise that every Haxe library is Ruby-compatible, that
every Ruby or Rails API already has a typed facade, that every shared function
belongs on two targets, or that generated Ruby is byte-for-byte what a
particular person would have written. Unsupported surfaces must fail clearly
or stay outside the documented contract.

## Choose Plain Ruby Or Rails When

- the application is small or short-lived;
- the team does not want a second language or a build step;
- the code is mostly glue over dynamic gems that have no typed contract;
- you depend on changing code live in the console;
- you need a platform or database that the matrix does not verify, and you
  cannot verify it yourself;
- the open licence question blocks you.

RubyHx and RailsHx pay off when:

- renames and schema changes are frequent;
- views, params, and routes drift apart;
- domain states should be closed enums with exhaustive handling;
- server and browser must agree on names or on selected logic;
- coding agents write much of the code, and you want a fast check on names.

## How To Evaluate It

1. **Read the output first.** Open
   [`todos_controller.rb`](../test/snapshots/m1/todoapp_rails/app/controllers/todos_controller.rb)
   and
   [`_typed_form.html.erb`](../test/snapshots/m1/todoapp_rails/app/views/todos/_typed_form.html.erb).
   Decide whether your team would accept this Ruby in review.
2. **Compile the reference app.** Run the command in the README "Try It"
   section. It needs Node.js and no Ruby.
3. **Break it.** Rename a column in `models/Todo.hx`, or make a typo in
   `TodosController.hx`, and read the error. Judge the messages yourself.
4. **Run it.** `rake todoapp:start` prepares and starts the Rails app.
   `npm run test:rails-integration` runs its Rails tests.
5. **Try one boundary of your own.** Wrap one existing service or ERB partial
   with a typed contract. Follow
   [Gradual Adoption](railshx-gradual-adoption.md). Keep the Ruby as the
   source of truth.
6. **Check the limits against your needs.** Read the "Not yet" list in the
   README, the [Compatibility Matrix](compatibility-matrix.md), and the
   licence note above.

## Is It For Me Today?

| Your situation | Answer today |
| --- | --- |
| New Rails 8.1 app, SQLite or a database you will verify, team open to Haxe | Yes. Start from `examples/todoapp_rails` and the [tutorial](railshx-skeleton-and-todoapp-tutorial.md). |
| Existing Rails app, one area with frequent rename or drift bugs | Yes, for that area. Keep the rest in Ruby. |
| Ruby library or CLI where you want types | Yes, with support code in the output. See `examples/rubyhx_cli`. |
| You need signatures on a large existing Ruby codebase | Typed Ruby (Sorbet or RBS) is the closer fit. |
| Large single-page browser application | Keep TypeScript. RailsHx browser code targets Hotwire-style enhancement. |
| You need Haxe 5, Windows, or a registry install | Not yet. |
| You must know the licence of generated code now | Not yet (`haxe_ruby-z3lb.8`). |

## Sibling Projects

RubyHx is not the only Haxe compiler of this kind. Reflaxe.Elixir and its
Phoenix layer, PhoenixHx, apply the same idea to Elixir and Phoenix: typed
Haxe in, the host framework's own source out. RailsHx borrowed its typed
markup design from that project. The two share ideas, not a runtime, and each
is versioned on its own.

This matters to a RubyHx reader for one reason: Haxe source is less tied to
one target. The Reflaxe.Elixir repository contains an example,
[`17-railshx-to-phoenixhx-todo`](https://github.com/fullofcaffeine/reflaxe.elixir/tree/main/examples/17-railshx-to-phoenixhx-todo),
that ports the user-facing shape of the RailsHx todoapp to Phoenix. It is a
port with Phoenix-native concepts, not a recompile of the same files, and its
own README says that its browser check is a manual check, not required CI
evidence. Treat it as an illustration, not as a portability guarantee.

## Maturity And Claim Policy

The current public claim is **stable `1.x` for the documented and tested
surface**. It means supported workflows have compiler, snapshot, runtime,
browser, production, packaging, security, and independent-review evidence, and
the classified public boundaries carry the `1.x` compatibility guarantee. It
does not mean every Ruby gem, Rails API, Haxe library, database, browser, or
deployment platform is supported.

Use these wording rules:

- Say **“emits readable, ordinary Ruby”**, not “has no runtime support.”
- Say **“adopts gradually”**, not “automatically types arbitrary Ruby.”
- Say **“moves supported Rails mistakes to compile time”**, not “makes Rails
  bugs impossible.”
- Say **“can share selected implementation across Ruby and JavaScript”**, not
  “Ruby and JavaScript cannot share anything today.”
- Say **“a better authoring option where its guarantees pay off”**, not “a
  universal replacement for Ruby.”
- Say **“stable `1.x` for the documented and tested surface”** and keep the
  support-matrix limits adjacent to broader production claims.
- Say **“readable and Rails-shaped”**, not “looks hand-written.”
- Say **“closed states in Haxe domain code and `@:railsEnum` columns”**, not
  “closed states everywhere”: other Rails strings stay strings.
- Say **“supported mistakes fail at compile time”**, not “every Rails mistake
  fails at compile time”: the checks cover the documented surface.
- Say **“distributed through GitHub Releases”**, not “on RubyGems” or “on
  Haxelib.”
- Say **“verified on Ubuntu x86_64 with SQLite”** next to any platform claim.
- Present agent benefits as **mechanism plus hypothesis plus costs**, not as a
  measured result.
- Do not print a “latest version” number in prose. A release can ship from
  every `main` push; link to GitHub Releases instead.

Stable `1.0` is a compatibility and operating commitment, not a synonym for
“many features.” Major 1 was approved only after the cross-dimensional gate in
[RailsHx Production Readiness](railshx-production-readiness.md) and the
[independent readiness review](reviews/rubyhx-railshx-1.0-readiness-review.md)
were reconciled with exact-SHA evidence.

## Reusable Pitch

One sentence:

> RubyHx lets teams write typed Haxe and ship readable Ruby, either one
> component at a time or with Haxe as the primary source language, while Ruby,
> Rails, Bundler, gems, and deployment workflows stay in charge at runtime.

Short form:

> RubyHx is a typed Ruby authoring path, not a replacement runtime. Use Haxe’s
> inference, enums, pattern matching, macros, and multi-target compiler to catch
> supported mistakes earlier and share selected browser/server behavior. The
> result is ordinary Ruby that works with existing code and gems. RailsHx adds
> typed Rails APIs and TSX-like HHX views while still emitting native Rails
> artifacts, so teams can catch supported controller, model, route, params, and
> view mistakes before runtime. Teams can start with one critical component,
> modernize an existing app gradually, or author a complete Rails application
> without abandoning the Ruby ecosystem.

## Evidence Entry Points

- [Ruby Compiler Correctness](compiler-correctness.md)
- [Ruby Callable And Method ABI](ruby-callable-abi.md)
- [Ruby Extension Interop](ruby-extension-interop.md)
- [Ruby Profiles](profiles.md)
- [Agent Workflow](agent-workflow.md)
- [RailsHx Gradual Adoption](railshx-gradual-adoption.md)
- [RailsHx Typed Views And HHX](railshx-typed-views.md)
- [RailsHx Client JavaScript And Genes](railshx-client-javascript.md)
- [RailsHx Testing Strategy](railshx-testing-strategy.md)
- [RailsHx Production Readiness](railshx-production-readiness.md)
- [Compatibility Matrix](compatibility-matrix.md)
- [`examples/ruby_callable_abi`](../examples/ruby_callable_abi)
- [`examples/rails_interop_app`](../examples/rails_interop_app)
- [`examples/todoapp_rails`](../examples/todoapp_rails)
