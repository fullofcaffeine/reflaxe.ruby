<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/logo-dark.svg">
    <img alt="RubyHx and RailsHx" src="docs/images/logo-light.svg" width="420">
  </picture>
</h1>

<p align="center">
  <strong>Write typed Haxe. Ship ordinary Ruby.</strong><br>
  A typed way to write Ruby and Rails applications. The compiler package is <code>reflaxe.ruby</code>.
</p>

<p align="center">
  <a href="https://github.com/fullofcaffeine/reflaxe.ruby/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/fullofcaffeine/reflaxe.ruby/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <img alt="Maturity: stable 1.x" src="https://img.shields.io/badge/maturity-stable_1.x-2ea44f">
  <img alt="Haxe 4.3.7" src="https://img.shields.io/badge/Haxe-4.3.7-ea8220?logo=haxe&logoColor=white">
  <img alt="Ruby 3.3, 3.4, and 4.0" src="https://img.shields.io/badge/Ruby-3.3_%7C_3.4_%7C_4.0-cc342d?logo=ruby&logoColor=white">
  <a href="LICENSE"><img alt="GPL-3.0-only license" src="https://img.shields.io/badge/license-GPL--3.0--only-2563eb"></a>
</p>

<p align="center">
  <a href="docs/why-rubyhx.md">Why RubyHx?</a> ·
  <a href="#try-it">Try it</a> ·
  <a href="#railshx">RailsHx</a> ·
  <a href="docs/agent-workflow.md">Coding agents</a> ·
  <a href="docs/getting-started.md">Getting started</a> ·
  <a href="docs/README.md">Docs</a>
</p>

<p align="center">
  <img alt="An editor and a terminal. The permit list has the typo titel. The compiler reports that Todo has no attribute titel and asks: did you mean title? After the correction, it writes the Rails controller." src="docs/images/typo-to-ruby.gif" width="800">
</p>

<p align="center"><sub>A typo in a Rails permit list, found before Rails starts. The messages and the Ruby are from the compiler, shortened. The waiting time is cut.</sub></p>

> **Status:** stable `1.x` for the documented and tested surface. Every green `main` build can publish a
> release: see [GitHub Releases](https://github.com/fullofcaffeine/reflaxe.ruby/releases) and the
> [compatibility matrix](docs/compatibility-matrix.md).

**RubyHx** compiles typed [Haxe](https://haxe.org) to readable Ruby. **RailsHx** puts that compiler in
front of Rails: you write models, controllers, routes, migrations, views, and tests in Haxe, and the
compiler emits normal `app/models/*.rb`, `app/controllers/*.rb`, `.html.erb`, and `db/migrate/*.rb` files.

**For Ruby and Rails developers.** Rails resolves most names at run time: columns, params, route
helpers, partial locals. RailsHx checks the supported ones at compile time, then gives Rails the files it
expects. Rails, Bundler, and your gems still run the application. There is no new server or runtime.

**For Haxe developers.** RubyHx is a Reflaxe target with typed access to Ruby blocks, keywords,
modules, mixins, gems, and the Ruby standard library. It opens the Ruby and Rails ecosystem to Haxe code.

You can add one typed Haxe island to an existing Ruby system. You can also go
Haxe-first: write nearly all owned code in Haxe, and use the Ruby ecosystem
without making Ruby your day-to-day authoring language. Haxe is a build
dependency, not a second production runtime.

## See It: One Mistake, Four Views

**1. Plain Rails** (`npm run test:plain-rails-claims` checks this behaviour). The permit list has a typo:

```ruby
attrs = params.require(:todo).permit(:titel, :notes)
Todo.create(attrs) # Rails filters out the real :title key. Nothing fails on this line.
```

**2. RailsHx source**, from [`TodosController.hx`](examples/todoapp_rails/src/controllers/TodosController.hx),
with the same typo. `permit` accepts only names that the `Todo` model declares:

<!-- error: permit-attribute-typo -->
```haxe
var todo = user.todos.build(permit(Todo, [titel, priority, notes]));
```

**3. The compile error.** The Rails test suite does not have to run:

<!-- error: permit-attribute-typo -->
```text
examples/todoapp_rails/src/controllers/TodosController.hx:42: characters 45-50 : permit: Todo has no attribute "titel". Did you mean "title"? Declare it with @:railsColumn, or with @:railsExternalAttribute when it is not a column.
```

**4. The emitted Ruby**, after the fix ([snapshot](test/snapshots/m1/todoapp_rails/app/controllers/todos_controller.rb)):

```ruby
todo = user.todos.build(self.params().require("todo").permit([:title, :priority, :notes]))
```

The form in [`TodoFormView.hx`](examples/todoapp_rails/src/views/TodoFormView.hx) and the Haxe request
test use the same `Todo.f.title`. Rename the column once, and all three places compile again or fail.

## A Real Rails App, Written In Haxe

[`examples/todoapp_rails`](examples/todoapp_rails) has sign-in with Devise, tasks, user management, jobs,
mail, and a live chat. The models, controllers, routes, migrations, views, and browser code are Haxe.
Rails runs the generated files. Start it with `rake todoapp:start`.

<p align="center">
  <img alt="The sample app: a form to add a task, and a list of four open tasks with their priority and notes." src="docs/images/todo-board.png" width="800">
</p>

The chat uses Turbo Streams. A note that one person posts appears in the other browser at once:

<p align="center">
  <img alt="Two browsers show the same chat room. The person in the first browser posts a note, and it appears in both." src="docs/images/live-chat.gif" width="800">
</p>

The view, the broadcast, and the browser test share one Haxe name for the stream and the list. A
misspelled name does not compile.

## Rails Over Rails

Rails is already productive. Its conventions, generators, console, and tests find many mistakes fast.
RailsHx does not replace them. It adds a compile step that checks names before Rails resolves them.

| Idiomatic Rails | What RailsHx adds | Rails behaviour retained |
| --- | --- | --- |
| `Todo.where(is_completed: false).order(title: :asc)` | Column names and value types come from the model. A typo, a wrong value type, or another model's field fails the compile. | The same ActiveRecord chain is emitted. |
| `message.user.name`, `user.todos.where(...)` | Association readers have the target model's type. A misspelled attribute or column fails the compile; an optional `belongs_to` is `Null<User>`. | The same association calls are emitted. |
| `params.require(:todo).permit(:title)` | The permit list takes model field references. | `require(...).permit([...])` is emitted. |
| `form.text_field :title` in ERB | Typed HHX markup: tags, locals, and field references are checked together. | ERB is emitted; ActionView renders it. |
| `resources :todos` and `todos_path` | Routes name real controller actions. Helper signatures are generated from `rails routes`. | `config/routes.rb` is emitted; Rails names the helpers. |
| `add_index :todos, :priority` | Unknown tables and columns, and a foreign key before its table, fail the compile. | A normal migration is emitted; `bin/rails db:migrate` runs it. |
| `WelcomeJob.perform_later(42, "a@b.c")` | `performLater` takes the argument types of `perform`. | An `ActiveJob::Base` subclass is emitted. |
| Stream names, DOM ids, CSS hooks as strings | One Haxe module holds each name for the view, the browser code, and the browser test. | Turbo, ActionCable, and importmap work as usual. |

Each row has real source, real diagnostics, and limits in [Why RubyHx](docs/why-rubyhx.md).

## Why Haxe

- **Types with inference.** Most local code needs no annotations.
- **Enums and exhaustive `switch`.** A missed case in Haxe domain code is a compile error.
- **Macros.** Compile-time code reads your model, route, and template declarations and generates
  typed references. This is how RailsHx turns Rails naming conventions into checked names.
- **Markup in the language.** HHX views are Haxe expressions. See [Typed Views](docs/railshx-typed-views.md).
- **More than one target.** The same Haxe compiles to Ruby for the server and JavaScript for the browser.

## One Pipeline, Two Layers

```text
server Haxe / HHX  →  reflaxe.ruby  →  Ruby + Rails + ERB       →  Ruby/Rails runtime
shared/client Haxe →  Haxe + Genes  →  Rails importmap modules  →  browser
```

RubyHx is the pure-Ruby layer: compiler, runtime helpers, typed gem and stdlib interop. RailsHx adds
the Rails layer on the same pipeline. The browser lane uses a vendored Genes `0.4.14`, which emits
classic ES modules with no bundler. See [Client JavaScript](docs/railshx-client-javascript.md).

## Built For People And Coding Agents

- **Today.** Supported mistakes fail at compile time with a file and a character range. Names come from
  generated references, missing files fail closed, and generated apps carry an `AGENTS.md`. The loop is
  one command: `bundle exec rake hxruby:check`. See the [agent workflow](docs/agent-workflow.md).
- **Hypothesis.** A coding agent writes Rails names from memory. We expect faster, safer agent work when
  a wrong name fails in seconds instead of in a later request. This is not measured yet.
- **Costs.** Models know less Haxe than Ruby. Diagnostics are text only, and some are plain Haxe type
  errors without a Rails hint. Server backtraces point to generated Ruby, not to Haxe.

## Start Where It Pays

| Goal | Start here |
| --- | --- |
| Write a Rails app mainly in Haxe/HHX | [`examples/todoapp_rails`](examples/todoapp_rails) |
| Add Haxe to an existing Ruby/ERB app | [`examples/rails_interop_app`](examples/rails_interop_app), [Gradual Adoption](docs/railshx-gradual-adoption.md) |
| Share validation between Ruby and JavaScript | [`examples/shared_domain`](examples/shared_domain) |
| Write a Ruby library or CLI in Haxe | [`examples/rubyhx_cli`](examples/rubyhx_cli) |
| Expose blocks, keywords, and methods to Ruby callers | [`examples/ruby_callable_abi`](examples/ruby_callable_abi) |
| Install packages or generate an app | [Packages And Installation](docs/packages-and-installation.md) |

Every example, with the mistake it prevents, is listed in [examples/README.md](examples/README.md).
No all-at-once rewrite is required.

## Try It

You need Node.js `>= 22.14` and Ruby `>= 3.3`. `npm install` fetches Haxe `4.3.7` through lix.

```bash
git clone https://github.com/fullofcaffeine/reflaxe.ruby.git && cd reflaxe.ruby
npm install
npm run hello:rails
```

That compiles the reference Rails app and prints one generated controller. Then make a typo in
`examples/todoapp_rails/src/controllers/TodosController.hx` and run it again to read the error.
To run the app, use `rake todoapp:start`; it also needs Bundler and SQLite.

For pure Ruby, `npm run hello` compiles [`examples/hello_world`](examples/hello_world), prints the
generated `main.rb`, and runs it. Pure-Ruby output still carries support code: this one-line program
emits its `Main` class, Haxe standard-library shell files, and the `hxruby` helper. Continue with
[Getting Started](docs/getting-started.md), or
[add RailsHx to an existing Rails app](docs/add-railshx-to-an-existing-app.md).

## RailsHx

Each row is real source in the reference app and the file that the compiler emits for it.

| Check in Haxe | What ships |
| --- | --- |
| [`models/Todo.hx`](examples/todoapp_rails/src/models/Todo.hx) | [`app/models/todo.rb`](test/snapshots/m1/todoapp_rails/app/models/todo.rb) |
| [`controllers/TodosController.hx`](examples/todoapp_rails/src/controllers/TodosController.hx) | [`app/controllers/todos_controller.rb`](test/snapshots/m1/todoapp_rails/app/controllers/todos_controller.rb) |
| [`views/TodoFormView.hx`](examples/todoapp_rails/src/views/TodoFormView.hx) | [`app/views/todos/_typed_form.html.erb`](test/snapshots/m1/todoapp_rails/app/views/todos/_typed_form.html.erb) |
| [`routes/AppRoutes.hx`](examples/todoapp_rails/src/routes/AppRoutes.hx) | [`config/routes.rb`](test/snapshots/m1/todoapp_rails/config/routes.rb) |
| [`migrations/UpdateTodos.hx`](examples/todoapp_rails/src/migrations/UpdateTodos.hx) | [`db/migrate/20260101000001_update_todos.rb`](test/snapshots/m1/todoapp_rails/db/migrate/20260101000001_update_todos.rb) |
| [`test_haxe/…/TodosHaxeRequestTest.hx`](examples/todoapp_rails/src/test_haxe/controllers/TodosHaxeRequestTest.hx) | [`todos_haxe_request_test.rb`](test/snapshots/m1/todoapp_rails/test/generated/controllers/todos_haxe_request_test.rb) |
| [`client/TodoClient.hx`](examples/todoapp_rails/src/client/TodoClient.hx) | [`railshx/client/TodoClient.js`](examples/todoapp_rails/build/rails/app/javascript/railshx/client/TodoClient.js) |

The output is readable and Rails-shaped. It is not identical to hand-written Rails: you will see
explicit `self.` and `return`, method parentheses, and a few `HXRuby` helper calls. Existing apps can
keep Ruby and ERB as the source of truth and add typed boundaries step by step.

The typed surface also covers Turbo Streams, ActionCable, jobs, mailers, storage, zoned time,
instrumentation, and DeviseHx (a typed layer over Devise). See the
[todoapp tutorial](docs/railshx-skeleton-and-todoapp-tutorial.md) and [RailsHx guides](docs/README.md#railshx-guides).

## What Is Proven, And What Is Not

- **Generated shape.** Ruby, ERB, routes, and migrations are compared with committed snapshots, and two
  full compiler runs must match: `npm run test:snapshots`.
- **Compile-time checks.** Negative fixtures must fail with the expected message:
  `npm run test:negative`, `test:routes-dsl`, `test:hotwire-contract`, `test:rails-literal-escaping`.
- **Rails runs the output.** `npm run test:rails-integration` builds the reference app and runs its Rails
  tests. `npm run test:todoapp-playwright` drives it in Chromium.
- **Production build.** `npm run test:todoapp-production` precompiles assets and checks the release
  archive. It does not run a browser against production mode.
- **Shared behaviour.** One validation module gives byte-identical results on Ruby and JavaScript for
  seven vectors: `npm run test:full-stack-shared-behavior`.
- **Haxe semantics.** Fixtures must print the same output under `haxe --interp` and as Ruby: `npm run test:differential`.
- **Versions.** Haxe `4.3.7`; Node.js `>= 22.14.0` (Node 22 and 24 are tested); MRI Ruby `3.3`, `3.4`,
  and `4.0`; Rails `8.1` (CI locks `8.1.4.1`). CI runs on Ubuntu 24.04 x86_64 with SQLite.

**Not yet:** Haxe positions in server backtraces (`haxe_ruby-5ef1.5`); stable codes for every diagnostic
(there is a first set, with [checked examples](docs/diagnostic-examples.md)); macOS in CI (`haxe_ruby-99t1.15`);
PostgreSQL and MySQL at run time (`haxe_ruby-99t1.25`). Windows is unverified, and no bead tracks it.

**Costs:** a build step (6 to 10 s for a direct compile of the reference app in one local sample); a second language;
typed contracts to write for gems that have none; packages on GitHub Releases only, not RubyGems.org
or the Haxelib registry. See [trade-offs](docs/why-rubyhx.md#trade-offs-and-when-not-to-use-it).

## Maturity

The current claim is **stable `1.x` for the documented and tested surface**. The
[public contract](docs/public-contract.md) classifies what SemVer covers. It does not mean that every
Ruby gem, Rails API, database, browser, or platform is supported. Pin a release, and treat the tested
matrix as the guarantee. See [Production Readiness](docs/railshx-production-readiness.md).

## Explore

| Topic | Guide |
| --- | --- |
| Product thesis, comparisons, and trade-offs | [Why RubyHx](docs/why-rubyhx.md) |
| Setup, compiler defines, and first apps | [Getting Started](docs/getting-started.md) |
| Working with coding agents | [Agent Workflow](docs/agent-workflow.md) |
| Typed Rails views (HHX) | [Typed Views](docs/railshx-typed-views.md) |
| Haxe-authored browser JavaScript and Genes | [Client JavaScript](docs/railshx-client-javascript.md) |
| Blocks, keywords, modules, gems, and stdlib | [Ruby Interop](docs/ruby-extension-interop.md), [Stdlib Facades](docs/ruby-stdlib-facades.md) |
| Compiler errors, server backtraces, browser source maps, and generated-file ownership | [Debugging](docs/debugging.md) |
| Compile time and resource evidence | [Performance](docs/performance.md) |
| Support and reporting | [Support And Maintenance](SUPPORT.md) |
| Everything else | [Documentation Index](docs/README.md) |

## Development

`npm test` runs the full local matrix. Contributor workflow: [Repository Development](docs/development.md).

## License

The compiler is licensed under [GPL-3.0-only](LICENSE). The licence terms for generated output and for
the `hxruby` runtime files that the compiler copies into it are not yet stated (tracked as `haxe_ruby-z3lb.8`).
