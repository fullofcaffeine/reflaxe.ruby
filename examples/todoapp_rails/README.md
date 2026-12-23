# RailsHx Todo App

This is the end-to-end RailsHx sample for `reflaxe.ruby`. It shows typed Haxe authoring for Rails code while keeping the generated Ruby recognizable to a Rails app.

For the guided walkthrough of the generated RailsHx skeleton and this larger
dogfood app, see [`docs/railshx-skeleton-and-todoapp-tutorial.md`](../../docs/railshx-skeleton-and-todoapp-tutorial.md).

## Quick Start

From the repository root:

```bash
eval "$(rbenv init - zsh)" # if your shell has not initialized rbenv yet
rake todoapp:start
```

Open [http://127.0.0.1:3000/](http://127.0.0.1:3000/). The generated Rails app is materialized under `examples/todoapp_rails/build/rails`; treat it as generated output. The source of truth is the Haxe/HHX code in `examples/todoapp_rails/src/**` plus compiler/std code in `src/**` and `std/**`.

For the RailsHx edit loop, start the app with the integrated watcher:

```bash
rake todoapp:dev
# compatibility aliases:
rake todoapp:start:watch
WATCH=1 rake todoapp:start
rake 'todoapp:start[watch]'
```

That prepares the app once, then runs Rails and one change-aware watcher
together. The child watcher skips a duplicate initial compile, stays idle while
the checked inputs are unchanged, and debounces an edit burst before refreshing
generated Rails files. Rails serves those files through normal
ActionController/ActionView, so a browser refresh is enough for most
template/controller changes.

## What The Sample Proves

- Haxe-authored ActiveRecord models with `@:railsModel`, typed `@:railsColumn(...)` metadata, associations, validations, and timestamps.
- Compile-time model metadata that powers typed field refs, params, migrations, and helpers without emitting internal schema methods into Rails models.
- Haxe-authored ActionController logic with inferred typed `Relation<Todo, criteria>` query chaining, `ParamsMacro.requirePermit(this.params(), Todo.railsParamKey, [Todo.f.title, ...])` strong-params generation, and `ViewMacro.renderTemplateWithLayoutStatus(...)` typed locals plus a typed `Status` value for Rails rendering.
- Haxe-owned ActionView artifact generation through `@:railsTemplate(...)`, which materializes the Rails-native ERB file under `app/views`.
- Haxe-authored typed ActionView partials through `@:railsTemplateAst(...)`, Rails HHX inline markup that lowers to the typed `HtmlNode`/`HtmlAttr` AST; the compiler type-checks embedded expressions such as `todo.title`, typed conditionals/loops, typed partial locals, route helper calls, and typed form locals before emitting ERB.
- HHX-first ActionView authoring: the index page and all extracted view pieces are authored as typed HHX, while Rails-native ERB is compiler output.
- Haxe-authored JavaScript compiled through the Genes ES-module lane into the Rails importmap/Turbo flow, so progressive behavior can stay in typed Haxe while Rails serves standard `app/javascript/**` assets. The client uses typed `@:async` methods plus `@:await`/`await(...)` helpers; Genes emits native ES `async`/`await`, not a RailsHx runtime. The chatroom slice uses typed HHX `<turbo_stream_from>` plus server-rendered `TurboStreams.broadcastPrependTo(...)`, so Rails/Turbo owns realtime DOM mutation while Haxe owns safer stream names, targets, templates, locals, selectors, and form hooks.
- Haxe-authored Rails migrations through `@:railsMigration(...)`; the compiler emits standard timestamped `db/migrate/*.rb` ActiveRecord migration files from typed snapshot operations.
- Haxe-owned Rails routing through `src/routes/AppRoutes.hx`; the compiler emits standard `config/routes.rb`, and generated route helper externs under `src/routes/Routes.hx` still come from Rails route output. The sample includes typed `todos`, `chat_messages`, `users`, `DeviseRoutes.deviseFor(UserAuth.scope, {only: [Sessions]})`, and a Haxe-owned guest sign-in route, plus one Rails-owned `legacy_health` route to prove existing Rails routes can remain Rails-owned while Haxe consumes them through typed helpers.
- DeviseHx auth contracts in a real Rails flow: Devise owns Warden, encrypted passwords, sessions, and route expansion; Haxe owns `src/app/auth/UserAuth.hx`, typed `@:devise(...)` model metadata, `beforeAction(UserAuth.authenticate)`, typed `current/currentRequired/signIn` calls, and HHX composition around Devise route helpers.
- CI smoke coverage that compiles the Haxe app, checks generated Rails Ruby, and runs Rails runtime tests when local Rails gems are available.

## Try It: Let The Compiler Catch Rails Mistakes

Each edit below is a mistake that plain Rails reports at request time, in a
background job, or not at all. Make the edit, run `rake todoapp:compile`, and
read the Haxe error. The same notes sit beside the code as `Try it` comments.
`npm run test:plain-rails-claims` checks the "Plain Rails" column, except the
background broadcast, the browser, and the nil `current_user`.

| Edit | Haxe compile error | Plain Rails |
| --- | --- | --- |
| `src/routes/AppRoutes.hx`: `to(TodosController, completd)` | `to references missing controller action "completd"`<!-- error: route-action-typo --> | `ActionNotFound` when the URL is requested |
| `src/controllers/TodosController.hx`: permit `[Todo.f.title, User.f.email]` | `requirePermit field refs must belong to the same model as the typed params root`<!-- error: permit-other-model-email --> | The param is silently dropped |
| `src/views/TodoFormView.hx`: add `<text_area name=${User.f.email}>` | `Rails form field refs must belong to the same model as the typed <form_with> scope`<!-- error: form-field-other-model --> | Posted as `todo[email]`; strong params drop it |
| `src/controllers/TodosController.hx`: delete the `todoCount:` render local | `renderTemplate locals do not match the Template<TLocals> contract`<!-- error: render-local-missing --> | `undefined local variable` when the view renders |
| `src/shared/ChatRoomContract.hx`: return `{msg: message}` | `Object requires field message`<!-- error: chat-local-name --> | An error inside a background broadcast |
| `src/views/ChatPanelView.hx`: change the `<ul id>` to `"railshx-chat-lst"` | `@:railsDomTargets could not find static id="railshx-chat-list"`<!-- error: dom-target-literal --> | The Turbo Stream silently does nothing |
| `src/controllers/SessionsController.hx`: call `UserAuth.currentRequired(this)` | `Controller action "createGuest" calls a value requiring filter "authenticate_user!"`<!-- error: current-user-without-filter --> | A nil `current_user` at run time |
| `src/migrations/UpdateUsers.hx`: `AddColumn("userz", ...)` | `references unknown table "userz"`<!-- error: migration-table-typo --> | The migration fails on deploy |
| `src/models/Todo.hx`: change `inverseOf: "todos"` to `inverseOf: "todoz"` on `user` | `@:belongsTo option inverseOf on Todo.user names "todoz", but User has no association with that name. Did you mean "todos"?`<!-- error: model-inverse-typo --> | `InverseOfAssociationNotFoundError` when the association is first used |
| `src/views/ChatMessageView.hx`: change `message.user.name` to `message.user.nmae` | `models.User has no field nmae`<!-- error: association-field-typo --> | `NoMethodError` when the row renders |
| `src/models/User.hx`: change `role == Admin` to `role == Role.Owner` | `Abstract<models.Role> has no field Owner`<!-- error: enum-value-unknown --> | `role == "owner"` is always false, and `where(role: "owner")` finds nothing, with no error |
| `src/models/Role.hx`: add `var Owner = "owner";` | `Unmatched patterns: Owner`<!-- error: enum-value-added --> at the `switch` in `User.roleLabel` | The label helper falls through to its default branch |
| `src/models/Todo.hx`: rename `title` to `name` | First `@:validates target title must match a @:railsColumn field`<!-- error: column-renamed-model -->; then `has no field title`<!-- error: column-renamed-fields --> at each `Todo.f.title` and `todo.title`. The old migrations stay valid; add one with `RenameColumn` | `NoMethodError` or a dropped param, one request at a time |

Known limits, also noted beside the code:

- Raw permit strings such as `"pasword"` compile; only field refs are checked.
- Names that a migration defines are not compared with the model, so `Column("titel", ...)` inside `CreateTable` compiles.

## Source Layout

- `src/models/Todo.hx` and `src/models/User.hx` are RailsHx ActiveRecord models.
- `src/models/Role.hx` is the closed set of user roles, a Haxe enum abstract. `User.role` has that type and `@:railsEnum({validate: true})`, so the model emits `enum :role, {member: "member", admin: "admin", maintainer: "maintainer", guest: "guest"}, validate: true`. Haxe code writes `role == Admin`, `User.build({role: Member})`, and `User.where({role: Admin})`; a String or an undeclared role does not compile, and `User.roleLabel` is an exhaustive `switch`.
- `src/models/Priority.hx` is a Rails enum over an integer column. `Todo.priority` maps each name to its stored number with `@:railsEnum({values: {normal: 0, high: 1, urgent: 2}, validate: true})`, so `ORDER BY priority DESC` puts urgent work first. The form offers the values in a `<select>`, and the list shows a label for high and urgent work.
- `src/jobs/SendWelcomeEmailJob.hx`, `src/mailers/UserMailer.hx`, and the two `src/views/WelcomeEmail*View.hx` files send the welcome mail. The `after_create_commit` callback of `User` enqueues the job with the user record (Rails stores a GlobalID), and the job delivers a mail with an HTML and a text part. In development, Rails writes each mail to `tmp/mails` of the generated app, so you need no mail server. `src/previews/UserMailerPreview.hx` shows the mail at `/rails/mailers/user_mailer/welcome`. In production, set `config.action_mailer.smtp_settings` and a persistent Active Job queue.
- `src/models/ChatMessage.hx` is the typed chatroom model: it owns the `chat_messages` table contract, `belongsTo` user association, validation metadata, and newest-first relation scope used by the controller and HHX.
- `src/migrations/CreateTodos.hx` is the Haxe-authored Rails migration snapshot source; generated Ruby lands at `db/migrate/20260101000000_create_todos.rb`.
- `src/migrations/UpdateTodos.hx` changes `todos` after the first snapshot: a reversible column change, a named deferrable foreign key (without `ON DELETE CASCADE`: on SQLite a later table rebuild of `users` would fire the cascade and delete todos, and the compiler reports that as warning `RHX2014`), the `priority` column (`NOT NULL DEFAULT 0`, so existing rows need no backfill) with its check constraint and indexes, and a reversible index rename. `src/models/Todo.hx` declares the matching typed `priority` column.
- `src/migrations/UpdateUsers.hx` adds the user profile columns. `email` is required and unique, so the migration adds it nullable, backfills one distinct placeholder per existing row, sets `NOT NULL`, and only then adds the unique index. A shared default plus a unique index would fail on any table with two rows. The backfill is the typed operation `Backfill`: it reads the rows in batches, needs no SQL, and does not use the `User` model of today. `src/migrations/AddDeviseToUsers.hx` adds Devise's encrypted password column in a later snapshot.
- `src/migrations/DeduplicateTodosUserForeignKey.hx` repairs a mistake in the two `todos` migrations: `CreateTodos` adds a foreign key on `todos.user_id` through its `Reference`, and `UpdateTodos` added a second one, so `db/schema.rb` listed `add_foreign_key "todos", "users"` twice. The repair removes both keys and adds one back. It is a new migration, not an edit, because an edit does not run again on a database that already holds both keys.
- Every migration lists `knownModels`, so the compiler checks table names and references to existing columns against the typed models. `AddColumn("userz", ...)`, `ChangeColumn("todos", "titel", ...)`, or `Index(["titel"], {})` is a compile error. Names that an operation defines (a `CreateTable` table or column, an `AddColumn` column) are not checked. A migration without `knownModels` gets a weaker check: a table name that no model, migration, or `externalTables` entry declares but that is one edit away from one (`"userz"` for `"users"`) is a warning, and `-D reflaxe_ruby_strict_migration_tables` makes it an error.
- The earlier migrations were edited in place because the todoapp database is disposable. A real app adds a new migration instead of editing one that has already run, as `DeduplicateTodosUserForeignKey` does. `src/models/User.hx` owns the current field/validation/helper contract and emits Devise's normal `devise :database_authenticatable, :validatable` macro.
- `src/migrations/CreateChatMessages.hx` adds the chatroom table as a migration snapshot. The generated Rails migration is ordinary ActiveRecord, while Haxe keeps the table, reference, index, and timestamp operations reviewable.
- `src/app/auth/UserAuth.hx` is the app-local DeviseHx contract: `scope` carries `DeviseScope<User>` plus compiler-readable route metadata, `authenticate` lowers to `before_action :authenticate_user!`, and `current/currentRequired/signIn/signOut` lower to ordinary Devise helpers while keeping Haxe type checking.
- `src/controllers/ApplicationController.hx` is the Haxe-owned equivalent of Rails' app base controller and generates `app/controllers/application_controller.rb`; app controllers inherit from it instead of extending the raw ActionController facade directly.
- `src/controllers/TodosController.hx` is a RailsHx controller using typed params, typed Devise current-user lookup, typed relation queries, and route helpers. The board itself is protected through `beforeAction(UserAuth.authenticate)`; Devise renders the login page first, while the Haxe-owned guest action creates a real Devise session for demos.
- `src/controllers/SessionsController.hx` demonstrates a Haxe-owned guest convenience action layered over real Devise. Regular login/logout routes come from Devise; the guest action calls typed `UserAuth.signIn(this, guest)` and emits ordinary `sign_in(:user, guest)`.
- `src/controllers/ChatMessagesController.hx` demonstrates the Hotwire mutation seam: typed strong params create a chat message, `shared/ChatRoomContract.hx` supplies the stream, target, template, and locals contract for `TurboStreams.broadcastPrependTo(...)`, Turbo clients receive `head :no_content`, and HTML fallback redirects through normal Rails.
- `src/controllers/UsersController.hx` renders admin-only user CRUD through checked HHX locals, typed Devise current-user checks, typed params, and resourceful Rails routes. Its lifecycle declares `beforeAction(UserAuth.authenticate)` and then the app-owned `beforeAction(requireAdmin)`, which emit `before_action :authenticate_user!` and `before_action :require_admin`. A failed create or update re-renders the page with `status: :unprocessable_entity` and the rejected record, so the form (or that user's card) keeps the submitted values and shows the validation errors.
- `Todo.incomplete()` is a `@:railsScope`, so the model emits `scope :incomplete, -> { where(is_completed: false) }`. `Todo.openFor(userId)` builds the board query on it (`incomplete().where({userId: ...}).order(Todo.f.priority.desc()).order(Todo.f.title.asc()).limit(10)`), and the controller calls it for both the page render and the Turbo Stream refresh before it hands an array to HHX templates.
- `src/views/ApplicationLayoutView.hx` owns the Rails layout as typed HHX, including the doctype, Rails CSRF/CSP helper tags, stylesheet/importmap tags, and `<rails_yield />`; generated ERB lands at `app/views/layouts/application.html.erb`.
- `src/views/TodoIndexView.hx` declares the typed Rails template artifact and owns the full page shell as HHX; scalar locals project from Haxe names such as `todoCount` to Rails locals such as `todo_count`.
- `src/views/TodoComposerView.hx` composes the form through typed `<partial>` locals, passing the authenticated user display name into the typed form partial while the controller keeps `user_id` server-owned.
- `src/views/TodoSummaryView.hx` declares a typed HHX partial with `<if>` empty-state branching and `<for ${todo in todos}>` loop syntax, then generates `app/views/todos/_summary.html.erb`.
- `src/views/TodoDashboardView.hx` composes the summary partial through typed `<partial>` locals, emits a typed `<link_to>` route helper with nested HHX block content, and generates `app/views/todos/_dashboard.html.erb`, which the index renders with normal Rails locals.
- `src/views/TodoListView.hx` is the index's typed open-work list island: HHX validates the `todos` local, `<if>` branch, `<for>` loop binder, and `todo.title`/`todo.notes` expressions before generating `app/views/todos/_list.html.erb`.
- `src/views/TodoFormView.hx` uses HHX inline markup (`<form_with model=...>`, `<field_label>`, `<text_field>`, `<text_area>`, `<field_errors>`, `<submit>`) plus model-owned refs such as `Todo.f.title` and `Todo.f.notes` for a typed Rails form partial bound to a `Todo` record. The param scope comes from the type of the record. `TodosController.create` builds the record, calls `save`, and on failure re-renders the board with `status: :unprocessable_entity`; the bound form then shows the submitted values and the validation messages, and Turbo renders that 422 response without client code. A successful Turbo submit replaces the list and the form through two server-rendered Turbo Streams. The form intentionally does not render a `user_id` hidden field; `ParamsMacro.mergeField(attrs, Todo.f.userId, user.id)` adds the authenticated owner (`user`, from `UserAuth.currentRequired(this)`) in the controller.
- `src/views/DeviseLoginView.hx` is the typed Devise login page: Devise still owns Warden, password checking, sessions, and redirects, while RailsHx owns the HHX view, native `<email_field>` form helper, generated route helpers, and guest CTA. It generates `app/views/devise/sessions/new.html.erb`, so Devise consumes it exactly like a hand-written Rails view.
- `src/views/AppTopBarView.hx` is the authenticated app chrome: a typed `currentUser` local drives avatar/name/role/email, `Routes.usersPath()` is a normal visit to the admin page, and `AuthLinks.signOutPath(UserAuth.scope)` drives the Rails `button_to` logout form (it emits `destroy_user_session_path`).
- `src/views/ChatPanelView.hx` is the typed chatroom panel: `<turbo_stream_from>` subscribes through the generated `ChatRoomContract.streamName()`, `ChatMessage.f.body` drives the form field, `Routes.chatMessagesPath()` drives submission, and the initial message loop composes the typed row partial through the shared chat room contract. Like todos, chat authorship comes from `current_user` in the controller instead of a spoofable hidden field.
- `src/views/ChatMessageView.hx` is the server-rendered Turbo Stream row partial: `@:railsTemplate(...)` chooses the Rails partial path, `@:railsTemplateAst("render")` type-checks HHX before ERB emission, and `locals.message.body`/`locals.message.user.name` stay typed (`message.user` is the `@:belongsTo` reader, typed as `User`, and `ChatMessage.latest()` preloads it with `includes(ChatMessage.a.user)`) while `shared/ChatRoomContract.hx` owns stream, target, template, and locals wiring.
- `src/views/UserManagementView.hx` is a second HHX page showing typed user fields, typed `<select>` role options, route-helper links, and a `<turbo_frame>` wrapper around the admin board. The create form and each user card are bound with `model=`, so Rails fills the inputs, and `namespace=` keeps the input ids of the cards apart. The top bar opens `/users` as a normal page visit.
- `std/rails/turbo/Turbo.hx` provides a typed Haxe facade over Turbo lifecycle events, `Turbo.visit` actions/options, client frame helpers, server-side stream helpers, and typed stream names/targets, while `rails.action_view.HtmlNode.TurboFrame` powers HHX `<turbo_frame>` authoring. App code uses Rails-native Turbo semantics without stringly-typed logic. `std/rails/action_cable/**` still provides typed consumer/channel/stream/payload boundaries for custom non-DOM protocols, but the canonical chatroom DOM update path is plain Turbo Streams. Repeated behavior hooks live in `src/shared/TodoHooks.hx` and are exported to Playwright, which is the same source-of-truth pattern RailsHx should use for richer Turbo abstractions.
- `src/routes/AppRoutes.hx` is the Haxe-owned Rails routing source: `@:railsRoutes` plus typed controller/action refs emits normal `config/routes.rb` for todos, chat messages, users, the Devise session mapping, and the guest route. Rails still remains the helper-name oracle; `Routes.hx` is generated from actual Rails route output.
- `src/rails/config/routes_rails_owned.rb` is a commented Rails-owned route snippet. It models an existing hand-written Rails route that stays outside `AppRoutes.hx`; `Routes.hx` still exposes it as typed `Routes.legacyHealthPath()` after route-helper generation.
- `src/shared/TodoHooks.hx` centralizes behavior-bearing slots, IDs, selectors, data attributes, and storage keys as typed Haxe constants shared by HHX templates, Haxe JS, and Playwright. HHX takes a constant as a value (`class=${TodoHooks.formClass}`) and as an attribute name (`<button_to ${TodoHooks.sessionAttr} ...>`), so no view repeats a `data-railshx-*` name.
- `src/shared/ChatRoomHooks.hx` and `src/shared/ChatRoomContract.hx` split the chat room contract into browser-safe `@:hotwireHooks` declarations and a server-side `@:hotwireContract`. The macro generates typed stream/target/readiness selectors for Playwright plus typed stream/target/row-template accessors for Rails; only the domain locals mapper remains explicit.
- `../shared_domain` is the separate executable proof for substantive pure-domain sharing: the same typed validation, closed errors, serialization, and seven vectors run as Ruby and JavaScript. The todoapp keeps Rails and DOM effects at their native edges instead of pretending they are shared behavior.
- `src/tools/ExportTodoHooks.hx` materializes those Haxe-owned hooks into `src/e2e/todo_hooks.ts`, so browser tests import the same selector contract instead of copying string literals.
- `src/client/TodoClient.hx` compiles through Genes to `app/javascript/railshx/todo_client.js` plus importmap-friendly ES modules under `app/javascript/railshx/**`. It owns progressive enhancement only where the browser owns behavior: typed Turbo lifecycle hooks, smooth same-page navigation, scroll-position preservation after create, chat/session form binding, and transient typed-status flashes. The chat composer uses `rails.hotwire.TextAreaComposer` so Enter submits through the normal Turbo form pipeline, Shift+Enter keeps newlines, and successful submits clear the textarea without app-local raw JS. It does not subscribe to the chat stream or duplicate chat-row HTML; `turbo_stream_from` and server-rendered Turbo Streams handle realtime DOM updates. Async methods use `@:async` plus `@:await expr` where that reads closest to JavaScript/TypeScript; the older `await(expr)` helper remains available for grouped expressions. Genes emits native JavaScript `async`/`await` while keeping completion typed in Haxe. Todo, chat, and session mutations retain normal Rails redirects or Turbo Stream responses where Rails owns them.
- `src/assets/stylesheets/application.css` is copied into Rails' asset path; HHX owns structure, CSS owns presentation.
- Generated `config/routes.rb` is materialized from `src/routes/AppRoutes.hx`.
- Generated `app/views/todos/index.html.erb` is materialized from that Haxe template marker.
- `src/routes/Routes.hx` is generated from Rails route output and remains the typed route-helper extern used by controllers/templates.
- `db/migrate/20260101000000_create_todos.rb` is generated Rails migration output from the snapshot operations in `src/migrations/CreateTodos.hx`.

For the smallest possible route DSL example, see
`../rails_routes_dsl`. The todoapp intentionally shows the messier app shape:
Haxe-owned routes for greenfield code, one Rails-owned route for adoption, and
typed route helpers consumed from controllers, HHX templates, and tests.

## Command Guide

```bash
rake todoapp:start
```

Compiles Haxe/HHX, materializes the Rails app, prepares the development database, seeds demo data, and starts Rails. This is the normal one-command local start path.

```bash
rake todoapp:dev
```

Runs the same preparation step, then starts both Rails and the RailsHx watcher. Press Ctrl-C to stop both processes.

The older `rake todoapp:start:watch`, `WATCH=1 rake todoapp:start`, and
`rake 'todoapp:start[watch]'` forms remain aliases.

```bash
rake todoapp:compile
```

Compiles the RailsHx sample and refreshes generated Rails files in `examples/todoapp_rails/build/rails` without touching bundle state or the SQLite DB.

```bash
rake todoapp:prepare
```

Compiles Haxe/HHX, materializes the Rails app, runs `bundle check || bundle install`, prepares the development database, and seeds demo data. Run this once before using the app, and rerun it after dependency or migration changes.

`build/rails/db/schema.rb` is tracked, and Rails writes it: `db:prepare` and `db:migrate` dump it in the column order of the database. The tracked file is the dump of a fresh `bin/rails db:migrate`, and the test lanes fail if they change it. After a migration change, commit the regenerated file. If the file changes and no migration did, a local database from an older run has another column order: delete `build/rails/db/*.sqlite3` and restore the file.

```bash
rake todoapp:server
```

Starts Rails through the generated app-local `bin/rails` entrypoint with `127.0.0.1:3000` defaults. Override with normal environment variables:

```bash
PORT=3001 BIND=0.0.0.0 rake todoapp:server
```

```bash
rake todoapp:watch
```

Runs a lightweight standalone watcher for repo `src/**`, repo `std/**`, and
`examples/todoapp_rails/src/**`. Use it when Rails is already running or when
you deliberately want separate terminals; `rake todoapp:dev` is the preferred
coordinated loop. The watcher refreshes generated Ruby/ERB plus the
Haxe-authored JS client while Rails keeps serving the app.

The standalone watcher builds once by default. Set
`HXRUBY_WATCH_INTERVAL_MS` (default 100) and `HXRUBY_WATCH_DEBOUNCE_MS`
(default 50) to tune its source scan and edit-burst windows.

The watcher compiles each target through its own managed Haxe compile server
and prints `[todoapp] rebuilt <targets> in <ms> ms (server)` for each rebuild.
If the server has a problem, that rebuild runs as a direct compile and the line
ends with `(direct: <reason>)`. `HXRUBY_NO_SERVER=1` keeps every rebuild direct.
See [RailsHx Development Loop](../../docs/railshx-development-loop.md#managed-compile-server).

An edit rebuilds only the targets that read the edited file: a controller,
model or view rebuilds the Ruby target, `src/client/**` rebuilds the Genes
client, and a module that both import (`src/shared/**`) rebuilds both. Each
compile asks Haxe which files it read (`-D dump-dependencies`). Edits under
`src/rails/**` and `src/assets/**` are only copied into the Rails app. See
[Which Targets an Edit Rebuilds](../../docs/railshx-development-loop.md#which-targets-an-edit-rebuilds).

```bash
rake todoapp:test
```

Compiles, materializes, prepares the test DB, and runs the generated Rails test suite.
The generated suite is intentionally Rails-shaped: model tests cover
validations, scopes, and associations; controller/request tests cover route
wiring, typed strong params, invalid submissions, redirects, ordered open-work
rendering, and ActionView consumption.
Those Ruby tests live as ordinary Rails files under `src/rails/test/**`; the
materializer copies them into the disposable generated Rails app instead of
embedding Ruby test bodies inside build scripts.

```bash
rake todoapp:production
```

Runs the deployability dogfood lane for this sample: compile Haxe/HHX, compile Haxe-authored JS, materialize the Rails app, prepare the test database, run Rails tests, boot production for `zeitwerk:check`, precompile production assets, build `examples/todoapp_rails/build/release/todoapp_rails_release.tgz`, and assert the archive contains Rails-native generated controllers/models/views, generated Haxe JS, migrations, and no legacy `app/haxe_gen/**` tree.

```bash
rake todoapp:playwright
```

Runs the RailsHx browser sentinel: compile/materialize the generated app, compile the Haxe-authored Playwright spec from `src/e2e_haxe/**` into disposable ES modules under `tmp/e2e/generated/**`, prepare and seed the SQLite DB, boot Rails on a dedicated port, run Playwright specs from `examples/todoapp_rails/src/e2e`, and shut Rails down. Vanilla TypeScript specs remain first-class; Haxe-authored specs are useful when a browser test wants typed RailsHx hooks such as `shared.TodoHooks`.

Use the lightweight compile/output-shape lane when you only need to verify the Haxe-authored browser test artifact:

```bash
npm run test:haxe-playwright
```

Override the port or spec when debugging:

```bash
RAILSHX_PLAYWRIGHT_PORT=3101 RAILSHX_PLAYWRIGHT_SPEC=examples/todoapp_rails/src/e2e/todoapp.spec.ts rake todoapp:playwright
```

## Production Build Shape

For a real RailsHx app, Haxe/HHX compilation is a build step before the normal Rails production bundle is finalized:

```bash
bin/railshx-prod
# or:
RAILS_ENV=production bundle exec rake hxruby:production
```

The generated production runner delegates to `hxruby:production`, which compiles server Haxe/HHX, compiles Haxe-authored JavaScript, runs `zeitwerk:check`, and precompiles assets before a release artifact is finalized.

The production artifact must include generated Rails Ruby under ordinary Rails directories such as `app/controllers/**` and `app/models/**`, generated ActionView templates under `app/views/**`, generated Haxe JS under `app/javascript/railshx/**`, and generated migrations under `db/migrate/**`. The canonical source remains Haxe/HHX/Haxe JS; generated Rails files are build output. Runtime/support Ruby should be absent unless a feature actually needs it; if it is needed, it must be packaged under an explicit Railshx support namespace rather than mixed into app-owned Rails artifacts.

This sample proves that contract with `rake todoapp:production`, which is also wired into CI through the underlying RailsHx production dogfood lane.

## App Generator

RailsHx app/adoption files can be generated into a Rails app with:

```bash
bin/rails generate hxruby:install MyApp
rake rails:app ARGS="--output path/to/rails-app --name MyApp"
```

That writes `.haxerc`, `build.hxml`, `build-client.hxml`, `haxe_libraries/railshx.client.hxml`, `haxe_libraries/genes.hxml`, `haxe_libraries/helder.set.hxml`, `src_haxe/**`, `app/javascript/**`, `app/assets/stylesheets/application.css`, `config/importmap.rb`, `lib/tasks/hxruby.rake`, `Procfile.railshx.dev`, `bin/railshx-dev`, `bin/railshx-prod`, and `docs/railshx/gem_layers.md`. In an installed app, the same generator is exposed as:

```bash
bundle exec rake hxruby:gen:app NAME=MyApp
```

The generated app is intentionally not an empty Haxe project. It starts with a
typed `HomeController`, typed HHX `ApplicationLayoutView`, typed HHX
`HomeIndexView`, Haxe-owned `AppRoutes`, `Routes.hx` route-helper extern
placeholder, Haxe-authored client boot file, starter CSS/importmap wiring, and
the app-local `hxruby:start` / `hxruby:dev` Rake tasks. That mirrors the
shape exercised by this todoapp on a smaller scale: Haxe/HHX is the greenfield
source of truth, Rails receives normal generated Ruby/ERB/routes/assets, and
Rails-owned routes/templates/services can still be adopted later through typed
wrappers. See the top-level [README](../../README.md#railshx) and
[RailsHx Generators And Rails Tasks Design](../../docs/railshx-generators-and-tasks-design.md)
for the full starter workflow.

Route ownership is explicit in generated starters and scaffolds:

```bash
bin/rails generate hxruby:install MyApp --routes=haxe
bin/rails generate hxruby:scaffold Todo title:String --controller --routes=snippet
```

Use `haxe` for greenfield RailsHx routes, `rails` when an existing
`config/routes.rb` remains the source of truth, `snippet` when you want
reviewable instructions only, and `none` when route setup is handled elsewhere.

The generated `docs/railshx/gem_layers.md` is a user-facing template for
wrapping installed gems such as Devise. It documents the recommended
deterministic-first flow: install/configure the Ruby gem normally, inventory
what RailsHx can prove, generate conservative Haxe contracts, optionally ask an
LLM to improve the reviewed gaps, then trust only the code that passes Haxe
compile, Rails tests, and parity checks. See
[RailsHx Gem Layers](../../docs/railshx-gem-layers.md).

The Rails-facing generators are Ruby-native and package with the `hxruby` gem. For gradual adoption of existing Rails code, scaffold typed wrappers without touching Rails-owned ERB/Ruby:

```bash
bin/rails generate hxruby:adopt --service LegacyPriceFormatter --template legacy/badge --locals label:String,tone:String
bin/rails generate hxruby:adopt --service LegacyPriceFormatter --service-source app/services/legacy_price_formatter.rb
bin/rails generate hxruby:adopt --extension-source app/models/concerns/sluggable.rb --extension-module Sluggable
bin/rails generate hxruby:adopt --discover
rake rails:adopt ARGS="--service LegacyPriceFormatter --template legacy/badge --locals label:String,tone:String"
bundle exec rake hxruby:gen:adopt SERVICE=LegacyPriceFormatter SERVICE_SOURCE=app/services/legacy_price_formatter.rb TEMPLATE=legacy/badge LOCALS=label:String,tone:String
```

## Manual Compile

```bash
haxe -D ruby_output=examples/todoapp_rails/tmp/compiler \
  -D reflaxe_runtime \
  -D reflaxe_ruby_rails \
  -D railshx_strict_required_filters \
  -D reflaxe_ruby_strict_types \
  -cp src \
  -cp examples/todoapp_rails/src \
  -cp vendor/reflaxe/src \
  --macro reflaxe.ruby.CompilerBootstrap.Start() \
  --macro reflaxe.ruby.CompilerInit.Start() \
  -main Main
```

`-D railshx_strict_required_filters` makes `UserAuth.currentRequired(this)` a compile error in any action that no `beforeAction(UserAuth.authenticate)` covers. `-D reflaxe_ruby_strict_types` makes `Dynamic`, an unchecked `cast`, `untyped` and `Reflect` access a compile error in the app source; `build-client.hxml` and `build-e2e.hxml` set it too (see [Strict Types For App Code](../../docs/strict-types.md)). `rake todoapp:compile` and the snapshot gate use the same defines.

Generated app-owned Rails Ruby lands where a hand-written Rails app would put it: controllers in `app/controllers/**`, models in `app/models/**`, templates in `app/views/**`, and migrations in `db/migrate/**`. RailsHx should not generate a generic `app/haxe_gen/**` tree for Rails-owned artifacts.

The Haxe-authored client lane compiles through `examples/todoapp_rails/build-client.hxml`, which uses `-lib railshx.client` so `rails.turbo.Turbo`, `reflaxe.js.Async`, and typed event/action modules resolve without loading the Ruby target compiler or Ruby-only std overrides. The build uses Genes (`-lib genes`, `--macro genes.Generator.use()`, `--macro reflaxe.js.Async.enable()`, and `-D js-es=6`) so Rails receives readable ES module assets under `app/javascript/railshx/**` instead of one flattened JavaScript blob. Genes reads `@:async` metadata, while `reflaxe.js.Async.enable()` desugars `@:await expr` to the same typed helper as `await(expr)`, so Haxe-authored async code becomes normal ES `async`/`await`.

## Test

```bash
rake test:todoapp:static
rake test:rails:integration
rake test:rails:runtime
rake todoapp:test
rake todoapp:playwright
```

`test:rails:integration` always syntax-checks generated Ruby. It runs `rails db:migrate` and `rails test` when the generated Rails app bundle is available. `test:rails:runtime` is the mandatory runtime lane: it sets `REQUIRE_RAILS=1`, installs generated app bundles when needed, and runs both the todoapp Rails integration tests and the mixed Rails/RailsHx interop runtime tests.

`test:todoapp-playwright` is the real-browser layer, modeled after the PhoenixHx sentinel approach but Rails-native: Playwright validates browser-rendered ActionView, importmap/Turbo/Haxe-client boot, same-page link enhancement, and Turbo-backed form flows against a running generated Rails app.

## Testing Layers For Beginners

RailsHx tests have one important rule: choose the authoring language per test,
but keep the runtime boring. Raw Ruby/Rails tests and TypeScript Playwright
specs are supported directly. Haxe-authored tests are also first-class: they
compile into ordinary Rails/Minitest files through haxe.ruby, or ordinary
Playwright-compatible JavaScript through Genes.

In this app:

- `src/rails/test/**` contains vanilla Rails tests. Use this style when a tiny Ruby
  test is clearer or when the behavior is mostly Rails/gem-owned.
- `src/test_haxe/**` contains Haxe-authored Rails tests. Use this style when the
  test benefits from typed model fields, generated route helpers, typed params,
  DeviseHx scopes, or RailsHx contracts. They compile to `test/generated/**` in
  the materialized app, and `rake todoapp:test` runs them with the vanilla
  tests. The model tests share `createUser` through the Haxe base class
  `TodoappModelTest`; it gets no Ruby class, and each test file defines the
  helper as a private method.
- `src/e2e/**/*.spec.ts` contains vanilla Playwright specs. Use this style when a
  target-native browser test is the clearest shape.
- `src/e2e_haxe/**` contains Haxe-authored browser specs. Use this style when the
  test benefits from shared Haxe hooks, route constants, Turbo wrappers, typed
  payloads, or exercising the Genes client lane.

Generated RailsHx app/scaffold tests should default to Haxe-authored source.
That gives beginners one language for models, controllers, HHX, client code,
and tests, while still letting teams add raw Ruby/TS tests whenever those are
the better tool.

The todoapp is the canonical RailsHx dogfood app. When a RailsHx feature is
demonstrated here, add coverage at the Rails layer that would catch a real app
regression:

| Layer | Command | What it owns |
| --- | --- | --- |
| Compiler/static | `rake test:todoapp:static` | Haxe/HHX compiles, generated Ruby/ERB/JS shape, negative type-safety checks, strict-boundary policy. |
| Rails model/request | `rake todoapp:test` or `rake test:rails:integration` | ActiveRecord validations/scopes/associations, strong params, redirects, rendered templates, migrations, Rails test harness consumption. |
| Mandatory runtime | `rake test:rails:runtime` | Rails gems present, generated app can migrate and run Rails tests under the required runtime lane. |
| Browser UX | `rake todoapp:playwright` | Real browser rendering, Turbo/importmap/Haxe-client behavior, same-page navigation, Turbo form mutation flows, visible UX regressions. |
| Production | `rake todoapp:production` | Zeitwerk, production boot, asset precompile, release archive contents. |

## Current Boundary

RailsHx has a Haxe-authored migration lane: `@:railsMigration(...)` classes emit standard timestamped ActiveRecord migrations. The todoapp uses the production-preferred snapshot style, the same style that `bin/rails generate hxruby:migration CreateTodos title:string! notes:text user:references` writes. Each migration holds explicit operations in `public static final operations:Array<MigrationOperation>`, so an old migration does not change when model metadata changes.

The todoapp migrations use these operations:

- `src/migrations/CreateTodos.hx`: `CreateTable` with `Column`, `Reference`, `Index`, and timestamps.
- `src/migrations/UpdateTodos.hx`: `Reversible`, `ChangeColumn`, `AddForeignKey` (named, deferrable, not validated), `RemoveForeignKeyByNameIfExists`, `AddColumnIfNotExists`, `AddIndex`, `AddCheckConstraint`, `RemoveCheckConstraintIfExists`, `AddCompositeIndex`, `RenameIndex`, and `RemoveIndexByNameIfExists`.
- `src/migrations/UpdateUsers.hx`: `AddColumn`, `Backfill`, `ChangeNull`, and `AddIndex`.
- `src/migrations/CreateChatMessages.hx`: `CreateTable` with a named reference foreign key and a composite index.
- `src/migrations/AddDeviseToUsers.hx`: `AddColumn`.
- `src/migrations/DeduplicateTodosUserForeignKey.hx`: `Reversible` with an empty down list, `RemoveForeignKeyByNameIfExists`, `RemoveForeignKeyIfExists`, and `AddForeignKey`.

The operation set is larger than this app needs: change-table bulk blocks, join tables, schemas, enums, extensions, comments, unique and exclusion constraints, exact removals, and more. `std/rails/migration/MigrationOperation.hx` is the full list, and the compiler smoke fixtures in `scripts/ci/todoapp-rails-smoke.js` exercise the operations the todoapp does not use.

`knownModels: ["models.Todo"]` validates table, column, index, and foreign-key references against typed model metadata without re-emitting `create_table`. Every todoapp migration lists it. Because migrations are historical snapshots, an old `AddColumn` may add a field that exists on today's model, while duplicate additions inside the same migration are rejected. `externalTables: ["legacy_events"]` is the explicit escape for Rails-owned tables whose schema is not Haxe-owned. A migration without `models` or `knownModels` has no table check; the compiler only warns when one of its table names is one edit away from a model table, a table that a Haxe migration creates, or an `externalTables` entry (`RHX2013`; `-D reflaxe_ruby_strict_migration_tables` makes it an error). The compiler rejects duplicate migration timestamps, bad known table/column references, invalid column bounds, non-owned generated migration collisions, unsafe named reference foreign keys, polymorphic reference foreign keys, and known foreign-key tables that are created by later migrations. It also replays the foreign keys of all migrations in timestamp order and warns when a column still has two after the last migration; `-D reflaxe_ruby_strict_duplicate_foreign_keys` makes that an error. The same replay warns (`RHX2014`) when an operation rebuilds a table on SQLite while an `onDelete: Cascade` or `Nullify` foreign key points at it, because the rebuild inside the migration transaction deletes or nullifies the child rows (see [SQLite table rebuilds](../../docs/railshx-generator-workflows.md#sqlite-table-rebuilds-and-on-delete-actions)); `-D reflaxe_ruby_strict_sqlite_cascade_rebuilds` makes that an error. A later migration that removes the keys and adds one back ends the warning. `version: "8.1"` can pin the generated `ActiveRecord::Migration[...]` superclass for a Rails app. The compatibility path can still derive create-table output from referenced `@:railsModel` and `@:railsColumn` metadata through `models: [...]`, but production code should prefer explicit snapshots. `test:rails-integration` syntax-checks generated migrations and runs `rails db:migrate`/`rails test` when the generated app bundle is available; `test:rails-runtime` makes that runtime lane mandatory.

Name-only index and foreign-key removals do not contain the data Rails needs
to recreate those objects. Put them inside `Reversible(up, down)` with an
explicit opposite branch. Use `RemoveIndexExactly` or
`RemoveForeignKeyExactly` when Rails should recreate the complete definition
automatically. Their removal guard is separate from their restoration record.
Use `Irreversible(reason)` as the sole down operation when rollback cannot be
truthful; generated Ruby raises `ActiveRecord::IrreversibleMigration`. See
[exact migration removals](../../docs/railshx-exact-migration-removals.md) for
the API and proof boundary. Keep validation-only `ChangeTable` values separate
from schema changes, because Rails runs validation commands only during `up`.
The migration generator never uses generic `--force` to replace a Rails-owned
Ruby migration. A future ownership transfer requires a reviewed source digest.
The Rails integration gate applies the first migration, inserts two users and
one todo, applies the remaining migrations, and checks the rows. It then rolls
back to the first migration, checks that the rows are intact, rolls back to
version zero, and applies everything again before it runs the application
tests. The seeded rows make the gate exercise each `up` and `down` step on a
populated table.

RailsHx has the first typed ActionView seams: controllers render through `ViewMacro.renderTemplateWithLayout(this, Template.of(TodoIndexView), locals, Template.layout(ApplicationLayoutView))`, which type-checks locals in Haxe and lowers to a normal Rails `render(template:, locals:, layout:)` call. `ViewMacro.renderTemplate(this, template, locals)` is the form without an explicit layout. `ViewMacro.renderTemplateWithLayoutStatus(..., status)` adds a typed `Status`: `TodosController.renderBoard` and `UsersController.renderIndex` each take a `status:Status` parameter, and the compiler emits `status: status.to_sym()` so Rails receives a Symbol. Layouts use `Template.layout(ApplicationLayoutView)`, and owned partials/components use `Template.of(ViewClass)` or `RailsComponent.of(ViewClass, slot)` so missing or renamed HHX view classes fail during Haxe compilation instead of becoming stale Rails strings. `@:railsTemplate(...)` classes materialize Rails-native ERB artifacts into generated output from Haxe-owned template bodies. `@:railsTemplateAst("render")` is the default HXX-style typed template path: a static method returns `HtmlNode` authored as Rails HHX inline markup such as `return <div>${todo.title}</div>`. `RailsInlineMarkup` rewrites that markup into the typed `HtmlNode`/`HtmlAttr` AST (the lower-level `rails.action_view.H` facade builds the same AST by hand; the todoapp does not use it), Haxe validates embedded expressions/branch conditions/loop binders/partial locals/route helpers/form locals, and the compiler emits ERB. Current HHX tags include normal HTML, `${...}` text/attribute splices, `<if>`, `<for>`, `<link_to>`, `<button_to>`, `<partial>`, `<component>`, and the initial form-builder tags, including `<text_field>`, `<search_field>`, `<email_field>`, `<select>`, `<text_area>`, `<check_box>`, and `<field_errors>`; helper labels can use `text="..."`, static text children, or `${...}` expression children. `<select name=${User.f.role} options=${[{label: "Member", value: "member"}]}>` lowers to Rails `form.select` choices while keeping option labels/values typed in Haxe. `<field_errors name=${Todo.f.title}>` reads Rails' `form.object.errors[:title]` while keeping the field ref typed in Haxe. `<link_to>` and `<button_to>` both support nested HHX via Rails block-form helpers, so a Haxe block with child markup lowers to `link_to ... do` or `button_to ... do` instead of a custom runtime widget. `<component component=${RailsComponent.of(TodoCardView, TodoHooks.componentBodySlot)} locals=${{body: Slot.content(), ...}}>...</component>` captures typed HHX children and passes the captured ActionView buffer through a typed partial local. Raw ERB requires explicit `@:railsAllowRawErb` and is an escape hatch, not the canonical authoring path; the destination is a fuller typed Rails template layer inspired by `../haxe.elixir.codex`'s HXX/HEEx architecture.
Rails layout helper tags are typed HHX too: `<doctype_html />`, `<csrf_meta_tags />`, `<csp_meta_tag />`, `<stylesheet_link_tag />`, `<javascript_importmap_tags />`, `<rails_yield />`, `<yield_content name="..." />`, and `<content_for name="...">...</content_for>` lower to Rails-native ERB helpers. Layouts and named slots must follow the same rule as partials: author in HHX, generate ERB.
Behavior-bearing DOM hooks should follow the todoapp's `shared.TodoHooks` pattern: model slot names, IDs, data attributes, selectors, storage keys, and repeated behavior classes as typed Haxe constants, consume them from HHX and Haxe JS, and export them to Playwright with a Haxe tool when browser tests need the same contract. Styling-only classes can stay local to CSS/templates.

RailsHx ActiveRecord field refs are the default form/params seam. `@:railsColumn` fields generate `Todo.fields.title` / `Todo.f.title : Field<Todo, String>` and `Todo.railsParamKey : ModelKey<Todo>`. HHX form helpers accept those refs and lower them to Rails-native field names, while `ParamsMacro.requirePermit(...)` validates that permitted fields belong to the same typed params root before emitting Rails symbols.

RailsHx ActiveRecord queries now have the first typed relation seam. Model and relation `where({...})` checks object-literal keys and value types against `@:railsColumn` metadata, returns an inferred `Relation<Todo, criteria>`, and preserves that criteria through Rails-shaped chains such as `Todo.where({isCompleted: false}).where({title: "ship"}).order(Todo.f.title.asc()).limit(10).toArray()`. Association refs are generated as `Todo.associations.user` with `Todo.a.user` as the terse alias, so `Todo.includes(Todo.associations.user).joins(Todo.a.user)` lowers to normal Rails `includes(:user).joins(:user)` while Haxe rejects associations from the wrong model. `find(...)` uses the typed primary key and `findBy({...})` uses the same typed criteria object. The compiler lowers this to normal ActiveRecord calls such as `where(is_completed: false).order(title: :asc).limit(10).to_a`.

RailsHx association metadata accepts the first typed Rails option set directly on association annotations: `@:belongsTo({optional: false, foreignKey: "userId", inverseOf: "todos"})`, `@:hasMany({dependent: "destroy", inverseOf: "user"})`, and `@:hasMany({through: "todos", source: "user"})`. Haxe validates option names and literal shapes, checks explicit `foreignKey` values against `@:railsColumn` fields for `belongsTo`, verifies `through` references another association on the same model, and lowers Haxe field names such as `userId` into Rails-native names such as `user_id`. A `foreignKey` equal to the key Rails derives for a `belongsTo` (`user_id` for `user`) is not printed; any other key is printed as `foreign_key:`.

RailsHx model metadata stays Rails-native while adding compile-time checks. `@:validates` targets must resolve to `@:railsColumn` fields, `@:railsEnum` on a field typed as a Haxe enum abstract (`User.role : Role`) emits Rails `enum :role, {...}` with the names taken from that type, while the literal form `@:railsEnum({...})` on a `String`/`Int` field emits the same macro only when literal values match the field type, and method-level callbacks such as `@:beforeValidation` lower to ordinary Rails callback macros like `before_validation :normalize_title`. `@:railsCallback("after_commit")` exists for Rails callback names that do not yet have a Haxe shorthand, but it is still validated against the supported callback set.
