# RailsHx Generator Workflows

This guide is the app-facing companion to
[RailsHx Generators And Rails Tasks Design](railshx-generators-and-tasks-design.md).
The design doc explains ownership and architecture; this page shows what to run,
what Haxe source is created, what Rails artifacts are generated, and which Rails
task consumes those artifacts.

RailsHx is a typed Rails authoring layer. Rails remains the runtime owner for
database migrations, tests, Zeitwerk, assets, and boot. RailsHx owns typed Haxe
source, HHX templates, generated route contracts, generated Ruby/ERB/JS
artifacts, and the checks that keep those artifacts fresh.

## Daily App Loop

Start from a Rails app:

```bash
bin/rails generate hxruby:install MyApp
bundle exec rake hxruby:start
```

For active development:

```bash
bin/railshx-dev
# or: bundle exec rake hxruby:dev
```

That compiles server Haxe/HHX, compiles Haxe-authored client JS, starts Rails,
and keeps generated target artifacts current through one change-aware,
debounced watcher. It stays idle when checked HXML inputs have not changed and
does not repeat the initial server/client builds. Raw Rails commands still work
after artifacts are current, but the RailsHx wrappers are safer because they
compile first and then delegate:

```bash
bundle exec rake hxruby:db:migrate   # compile migrations, then rails db:migrate
bundle exec rake hxruby:test         # compile server/client artifacts, then rails test
bundle exec rake hxruby:rails TASK=zeitwerk:check
```

For production:

```bash
RAILS_ENV=production bundle exec rake hxruby:production
```

This compiles RailsHx outputs and then runs Rails-owned production checks such
as `zeitwerk:check` and `assets:precompile`.

## Generator Summary

| Command | Haxe source of truth | Rails artifact after compile | Rails consumer |
| --- | --- | --- | --- |
| `hxruby:install` | `src_haxe/**` (server and `client/`), route skeleton where Haxe owns the routes | Rails-native files (`app/controllers`, `app/models`, `app/views`), support code under `app/lib/railshx/**` with its Zeitwerk initializer, the client pins in `config/importmap.rb`. Existing Rails-owned files are kept | Rails boot/server |
| `hxruby:routes` | Rails-owned `config/routes.rb` or Haxe-owned `@:railsRoutes` | `src_haxe/routes/Routes.hx` externs | Haxe compile |
| `hxruby:translations` | Rails-owned YAML in `config/locales` | `src_haxe/i18n/Texts.hx` externs; see the [Translations Guide](railshx-translations-guide.md) | Haxe compile |
| `hxruby:model` | `src_haxe/models/*.hx` plus migration snapshot | model Ruby and `db/migrate/*.rb` | ActiveRecord, `db:migrate` |
| `hxruby:migration` | `src_haxe/migrations/*.hx` operation snapshot | timestamped ActiveRecord migration | `db:migrate` |
| `hxruby:controller` | `src_haxe/controllers/*.hx`, optional HHX views | Rails controller Ruby and `.html.erb` views | Rails request/render |
| `hxruby:scaffold` | model, migration, controller, HHX, tests, routes | ordinary Rails app slice | Rails app/test/runtime |
| `hxruby:adopt` | typed contracts for existing Ruby/Rails assets | Haxe externs/wrappers; no owned Rails rewrite | Haxe compile |

All generators follow manifest/header-backed ownership. They refuse to overwrite
Rails-owned files unless the file is already RailsHx-owned or the command uses
an explicit documented force/repair path.

The scaffold replaces a controller or a view that `hxruby:controller` wrote and
nobody edited. The other direction needs `--force`: `hxruby:controller` and
`hxruby:test` stop at a file of the scaffold, because they write only a starting
point. With `--skip`, `bin/rails generate` keeps each file that exists.

- Each command lists its files, as Rails does: `create`, `identical` for a file
  that is already the same, and `force` for a RailsHx file that it replaces.
- `--pretend` makes the same checks and prints the same list, and changes no file.
  `hxruby:model` and `hxruby:migration` print the source.
- `bin/rails destroy hxruby:scaffold` stops with an error and changes nothing. To
  remove a scaffold, delete its Haxe sources and its route. The next compile
  removes the Ruby files.

## Install

```bash
bin/rails generate hxruby:install MyApp
```

The same command serves a new skeleton and an existing Rails app. It checks
every target before it writes a file. If a file is in the way, it writes
nothing, names each file, and exits with a failure status. A second run
changes nothing.

It always writes these RailsHx-owned files:

```text
build.hxml
build-client.hxml
.haxerc
haxe_libraries/*.hxml
src_haxe/controllers/HomeController.hx
src_haxe/views/HomeIndexView.hx
src_haxe/client/Boot.hx
src_haxe/routes/Routes.hx
config/initializers/railshx_autoload.rb
docs/railshx/gem_layers.md
docs/railshx/hotwire.md
lib/tasks/hxruby.rake
Procfile.railshx.dev
bin/railshx-dev
bin/railshx-prod
```

`config/initializers/railshx_autoload.rb` is the Zeitwerk wiring for the
Rails-native layout. It makes `app/lib/railshx/generated` an autoload root,
because the generated support classes are top-level constants, and it tells
Zeitwerk to ignore `app/lib/railshx/runtime`. With it,
`bin/rails zeitwerk:check` passes and you add nothing to
`config/application.rb`. Restart Rails after the first compile, which creates
the directory. A custom `--rails-output-root` selects the legacy layout; there
the compiler emits `config/initializers/hxruby_autoload.rb` and the install
writes no autoload file.

For a file that Rails or you can own, the install looks at what the app
already has:

| File | Missing | Rails-owned (exists, not written by RailsHx) |
| --- | --- | --- |
| `config/importmap.rb` | New skeleton: written. Existing Rails app: not created (the app does not use importmap-rails). | Kept. The install appends the two RailsHx pins below a marker comment, and only the pins that the file does not have. |
| `app/javascript/application.js` | New skeleton: written. Existing Rails app: not created. | Kept. The install prints the line to add: `import "railshx/app"`. |
| `app/assets/stylesheets/application.css` | New skeleton: written with starter styles. Existing Rails app: not created. | Kept. The starter styles are not installed. |
| `app/views/layouts/application.html.erb` | The install writes `src_haxe/views/ApplicationLayoutView.hx`, and the compile emits the layout. | Kept. No Haxe layout is written, and the starter controller renders inside the Rails layout. |
| `config/routes.rb` | `--routes auto` selects `haxe`: the install writes `src_haxe/routes/AppRoutes.hx`. | `--routes auto` selects `rails`: routes stay in Ruby, and the install prints the route to add. |
| `config/application.rb` | Not written. | Never changed. The initializer above does the autoload wiring. |
| `AGENTS.md` | Written. | Kept. The rules go to `docs/railshx/agent_rules.md`, and the install prints the line to add. |
| `CLAUDE.md` | Written. It imports `AGENTS.md`. | Kept. The install prints the line to add. |
| `hxformat.json` | Written. The Haxe formatter then leaves out the HHX views, because it breaks `<>...</>`. | Kept. The install prints the pattern to add. |

An "existing Rails app" is a directory that has `config/application.rb`.

The install adds the pins and does not add the import for this reason: a pin
whose file is missing is harmless, because importmap-rails skips it. A static
`import` of a missing module stops the whole `application.js` in the browser,
Turbo included, and `app/javascript/railshx/app.js` exists only after
`bundle exec rake hxruby:compile:client`.

The starter Haxe sources under `src_haxe/**` are written one time. After you
edit one, or after `hxruby:gen:routes` rewrites `Routes.hx`, a later install
keeps your file and prints `Kept the existing ...`.

`--force` replaces the RailsHx-owned files in the first list and the starter
Haxe sources, including ones that you wrote by hand or edited. It also
replaces a Rails-shared file that RailsHx generated and you changed later. It
never replaces a Rails-owned `AGENTS.md`, `CLAUDE.md`, `hxformat.json`,
`application.js`, `application.css`, or `config/importmap.rb`.

Compile with:

```bash
bundle exec rake hxruby:compile
bundle exec rake hxruby:compile:client
```

Failure example: an existing hand-written `build.hxml` stops the install with
`Refusing to overwrite non-RailsHx-owned file ...` before any file is written.
If required Haxe build files are missing, `hxruby:doctor` and
`hxruby:production` fail instead of silently shipping stale generated Ruby.

## Routes

Rails-owned adoption mode:

```bash
bin/rails generate hxruby:routes
bundle exec rake hxruby:routes MODE=rails-owned
```

Haxe-owned greenfield mode:

```haxe
package routes;

import controllers.TodosController;
import rails.macros.RoutesDsl.*;

@:railsRoutes
class AppRoutes {
	static final routes = {
		root(to(TodosController, index));
		resources(models.Todo, TodosController);
	};
}
```

Compile/sync:

```bash
bundle exec rake hxruby:routes MODE=haxe-owned
```

RailsHx emits normal `config/routes.rb`, boots Rails, reads `rails routes`, and
generates typed `Routes.hx` externs from the actual Rails route table. Rails is
always the helper-name oracle.

`Routes.hx` holds a helper for each route that has a name. The arguments are the
required segments, in the order of the path. An optional segment, such as
`(/:locale)`, is no argument: Rails fills it from the current request and from
`default_url_options`. When the path starts with an optional segment, the
compiler passes the arguments by name (`note_path(id: id)`), because Rails would
give a positional one to the optional segment.

The task prints one line for each route that gets no helper, or whose helper
needs care:

| Route | What the task does |
| --- | --- |
| No name | Names the path. Rails has no helper; add `as:`. |
| `direct :name` | Names it. `rails routes` does not list it, so declare the helper in an extern class of your own. `resolve` has no helper at all. |
| A name that starts with `rails_` | Names it, except for the routes of Rails itself. |
| A route of a mounted engine | Writes the helper and says that only the engine has it. The application calls it through the engine (`blorgh.list_path`). |
| An optional segment before a required one, not at the start | Writes the helper and says when Rails raises `UrlGenerationError`. Write two routes instead. |
| Two names with one Haxe name (`v_1` and `v1`) | The second one keeps its Ruby name: `Routes.v1_path()`. |
| A glob before another segment (`/tree/*path/node/:id`) | Writes the arguments in the order of the path. Earlier releases wrote the glob last. When your `Routes.hx` changes, the task names each helper: check its calls, because Haxe accepts both orders. |

Failure example: a typed route target such as `to(TodosController, missing)`
fails at Haxe compile time because the controller action does not exist.

## Model

```bash
bin/rails generate hxruby:model Todo title:string! completed:boolean user:references!
```

Creates typed current model source:

```haxe
package models;

@:railsModel("todos")
@:railsTimestamps
class Todo extends rails.active_record.Base<Todo> {
	@:railsColumn({nullable: false})
	public var title:String;

	public var completed:Null<Bool>;

	@:railsColumn({nullable: false})
	public var userId:Int;

	@:belongsTo({foreignKey: "userId", optional: false})
	public var user:rails.ActiveRecord.BelongsTo<User>;
}
```

Also creates a migration snapshot source. After compile, Rails receives ordinary
ActiveRecord model/migration artifacts. Consume them with:

```bash
bundle exec rake hxruby:db:migrate
bundle exec rake hxruby:test
```

Failure example: rerunning over a non-owned model file fails unless ownership is
explicit, preventing a generator from rewriting a hand-written app model.

### Names

The generators take their names from Rails, so `hxruby:scaffold Category` gives
the same table, routes, and files as `rails generate scaffold Category`:

| You write | Model | Table | Route |
| --- | --- | --- | --- |
| `Category` | `Category` | `categories` | `/categories` |
| `Person` | `Person` | `people` | `/people` |
| `News` | `News` | `news` | `/news` |
| `order_item` | `OrderItem` | `order_items` | `/order_items` |
| `Admin::Category` | `Admin::Category` | `admin_categories` | `/admin/categories` |

- The rules of your app count: the generators read
  `config/initializers/inflections.rb`. Without Rails they use the default rules
  of Rails.
- The model writes its table name, for example `@:railsModel("categories")`,
  because the compiler does not read the rules of your app.
- A plural model name becomes singular, with a message. `--force-plural` keeps
  it.
- A model in a namespace is in a package: `models.admin.Category`.

RailsHx 1.x used to add an `s` to each name. An app with a table `categorys`
keeps it: when the model exists, the generators read its table name and use it.
They do not rename a table or a file.

### Names With A Namespace

`admin/posts` and `Admin::Posts` are the same name, as in Rails:

| Command | Haxe | Rails |
| --- | --- | --- |
| `hxruby:scaffold admin/post title` | `models.admin.Post`, `controllers.admin.PostsController`, `views.admin.posts` | `Admin::Post`, the table `admin_posts`, `Admin::PostsController`, `namespace :admin` in the routes |
| `hxruby:controller admin/posts index` | `controllers.admin.PostsController` | `Admin::PostsController` |
| `hxruby:mailer admin/notice` | `mailers.admin.NoticeMailer`, `previews.admin.NoticeMailerPreview` | `Admin::NoticeMailer`, its views in `app/views/admin/notice_mailer/`, and the preview `/rails/mailers/admin/notice_mailer` |
| `hxruby:adopt --schema --models Admin::Post` | `models.admin.Post` | Your `app/models/admin/post.rb` stays |

- Each part becomes a Haxe package, so it cannot be a Haxe keyword such as
  `class`, and it cannot have `..` or a sign such as a quote.
- The Rake tasks read only `Admin::Posts` as a namespace. For them `admin/posts`
  is the name `AdminPosts`, as in earlier releases.

### Field Types

`hxruby:model`, `hxruby:scaffold`, and `hxruby:migration` read `name:type` in the
same way:

| Rails spelling | Haxe spelling | Field type | Column |
| --- | --- | --- | --- |
| `string`, `string{80}`, or no type | `String` | `String` | `string` |
| `text` | | `String` | `text` |
| `integer`, `integer{8}` | `Int` | `Int` | `integer` |
| `bigint` | | `Int` | `bigint` |
| `float` | `Float` | `Float` | `float` |
| `decimal`, `decimal{10,2}` | | `Float` | `decimal` |
| `boolean` | `Bool` | `Bool` | `boolean` |
| `date` | `Date` | `ruby.Date` | `date` |
| `datetime`, `time` | | `rails.active_support.TimeWithZone` | `datetime`, `time` |
| `json`, `jsonb` | `Dynamic` | A typedef that you complete, for example `TodoMeta` | `json`, `jsonb` |
| `'enum{draft,published}'` | | An `enum abstract`, for example `TodoStatus` | `string` |
| `references`, `belongs_to` | | `userId:Int` and `user:BelongsTo<User>` | `user_id` |

- A Rails spelling accepts NULL, and `!` after the type gives `NOT NULL`:
  `title:string!`.
- A Haxe spelling is `NOT NULL`, because a `String` field always has a value.
  `title:Null<String>` accepts NULL.
- `:index` adds an index, and `:uniq` adds a unique one: `email:string!:uniq`.
- `subject:references{polymorphic}` writes `subjectId`, `subjectType`, and the
  polymorphic association. Its type is an interface that the generator also
  writes. Let each model that can be the target implement it.
- The model of a `references` field must exist before you compile. The generator
  names the ones that it does not find.

An unknown type, a name that the model cannot have, and a column that is there
twice stop the generator before it writes a file:

```text
Field "title" has the unknown type "strng". Did you mean string? Accepted types: string, text, ...
```

## Migration

```bash
bin/rails generate hxruby:migration AddStatusToTodos status:string:index \
  --known-models models.Todo
bin/rails generate hxruby:migration RemoveTitleFromTodos title:string! \
  --from-schema db/schema.rb
```

Creates an immutable Haxe operation snapshot:

```haxe
package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.*;

@:railsMigration({
	className: "AddStatusToTodos",
	knownModels: ["models.Todo"]
})
class AddStatusToTodos extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddColumn("todos", "status", StringColumn({})),
		AddIndex("todos", ["status"], {})
	];
}
```

The Ruby compiler emits a normal timestamped Rails migration under
`db/migrate/**`. Rails executes it:

```bash
bundle exec rake hxruby:db:migrate
```

Failure example: `--timestamp` fails if any existing migration already uses that
timestamp, duplicate migration class names are rejected before Rails runs, and
`--from-schema` fails closed for missing tables/columns or unsupported
`structure.sql` input. It reads names only, so a column type without a Haxe
type (`jsonb`, `uuid`) is accepted. `--from-schema` validates the current `db/schema.rb`
snapshot only. Schema-history inference and migration adoption were planned in
the closed bead `haxe_ruby-zsf`; the remaining chain is tracked in
`haxe_ruby-w7fn`.

### SQLite table rebuilds and ON DELETE actions

SQLite cannot change most column and constraint definitions in place. Rails'
SQLite adapter runs these changes through `alter_table`: it copies the table,
drops the old table, and renames the copy. These operations rebuild the table
(ActiveRecord 8.1, `connection_adapters/sqlite3_adapter.rb` and
`sqlite3/schema_statements.rb`):

| Rebuilds the table when it runs | Rebuilds the table only when it is rolled back |
| --- | --- |
| `ChangeColumn`, `ChangeNull`, `ChangeDefault`, `RenameColumn`, `RemoveColumn`, `RemoveColumns`, `AddTimestamps`, `RemoveTimestamps`, `AddForeignKey` and `RemoveForeignKey` (on the table that holds the key), `AddCheckConstraint`, `RemoveCheckConstraint`, `AddReference` with a foreign key, `RemoveReference`, and the matching `ChangeTable` members | `AddColumn` (its rollback is `remove_column`), and `AddReference` without a foreign key |

Most operations in the first column also rebuild the table when they are
rolled back, because their inverse is in the same column. In a
`Reversible(up, down)`, each list counts as written: `up` when the migration
runs, `down` when it is rolled back. `AddIndex`, `RenameIndex`, `RenameTable`,
and `CreateTable` do not rebuild a table.

The hazard: `alter_table` turns foreign keys off with `PRAGMA foreign_keys =
OFF`, but SQLite ignores that pragma inside a transaction, and Rails runs
each migration inside one. When Rails drops the old table, SQLite runs the
`ON DELETE` action of every foreign key that points at it:

- `onDelete: Cascade` deletes every child row;
- `onDelete: Nullify` sets the key column of every child row to NULL.

`onDelete: Restrict` and a foreign key without an `ON DELETE` action keep the
rows. The todoapp lost every todo this way: `fk_todos_users` had
`onDelete: Cascade`, and the later `ChangeNull("users", "email", false)`
rebuilt `users`.

The compiler replays the foreign keys of all `@:railsMigration` classes in
timestamp order and reports such a rebuild as warning `RHX2014`, at the
operation that rebuilds the table:

<!-- error: sqlite-cascade-todoapp -->
```text
[RHX2014] @:railsMigration ChangeNull rebuilds table "users" on SQLite when it runs and when it is rolled back, and the foreign key todos.user_id (ON DELETE CASCADE, added by migrations.UpdateTodos) deletes every row of todos. ...
```

To fix it, do one of these:

1. Remove `onDelete` from the foreign key, and declare `dependent: "destroy"`
   on the `hasMany` association, so that Rails removes the child rows. The
   todoapp does this. For a key that has already run, add a new migration
   that removes the key and adds it back without `onDelete`.
2. Add `disableDdlTransaction: true` to the migration that rebuilds the
   table. The pragma then takes effect, and the rebuild keeps the rows. The
   migration has no transaction, so a failure part-way leaves the earlier
   steps applied.

`-D reflaxe_ruby_strict_sqlite_cascade_rebuilds` makes the report an error.
PostgreSQL and MySQL change a table in place, so an app that never runs its
migrations on SQLite can turn the check off with
`-D reflaxe_ruby_no_sqlite_migrations`.

The check prefers silence to a false report: a removal clears every matching
key of the table, and `ExecuteSql` clears all keys. For a `Reference` without
`foreignKeyToTable`, the check uses the plural that Rails derives (`user` to
`users`).

### Tables From Models

`@:railsMigration({models: ["models.Todo"]})` creates the table from the model of
today. Rails runs a migration only one time in each database, so a later change
of the model needs a migration of its own.

**A new column.** Add the field to the model, and write
`AddColumn("todos", "status", StringColumn({}))` in a new migration. The compiler
sees the `AddColumn` and leaves the column out of the create migration, which
then has the text that it had when it ran. The same is true for `AddIndex`,
`AddReference`, `AddTimestamps`, and `ChangeTable`. A comment in the create
migration says which migration adds what:

```ruby
# AddStatusToTodos adds status later.
create_table :todos do |t|
```

Earlier releases wrote the column in both migrations. A new database, for example
in CI, then stopped with "duplicate column name".

**A column that you remove or rename.** The model of today does not have it, so a
new database never gets it, and the later migration fails there. The compiler
warns:

<!-- error: migration-model-column-missing -->
```text
[RHX2061] @:railsMigration RemoveColumnWithType of tags.label in migrations.UpdateTags fails in a new database. ...
```

Write `RemoveColumnIfExistsWithType`, or replace `models` with a `CreateTable`
that lists the columns of that time. `hxruby:migration` and `hxruby:scaffold`
write a `CreateTable`, so they do not have this problem.

**A unique column.** `@:railsColumn({unique: true})` says that the values are
unique. `index: true` makes the index that enforces it, so write both:
`@:railsColumn({index: true, unique: true})`. `unique: true` alone makes no index,
and the compiler warns with `RHX2060`. If the create migration has run, do not
change the column: add a migration with
`AddIndex("todos", "code", {unique: true})`. The index fails if the table has rows
with equal values, so remove these first.

`-D reflaxe_ruby_strict_migration_models` makes both warnings errors. The
compiler reads Haxe migrations only. It leaves a column alone when an earlier
`ExecuteSql` names it.

### Foreign Keys

A migration with `models` writes the foreign key of each `@:belongsTo` from the
model: the column is the `foreignKey` option or `<field>Id`, and the table is the
table of the associated model.

<!-- unchecked: lines from test/fixtures/rails_migration_keys/src_haxe/models/Post.hx, without the other fields -->
```haxe
@:railsColumn({index: true})
public var ownerId:Int;

@:railsColumn
public var parentId:Null<Int>;

@:belongsTo({foreignKey: "ownerId"})
public var user:BelongsTo<User>;

@:belongsTo({optional: true, className: "Post"})
public var parent:BelongsTo<Post>;
```

```ruby
t.references :owner, null: false, foreign_key: { to_table: :users }
t.references :parent, foreign_key: { to_table: :posts }
```

- `foreign_key: true` stays when Rails derives the same table from the name.
- A key column without the end `_id` becomes a `t.bigint` column and a
  `t.foreign_key` line.
- When the migration creates the other table later, `add_foreign_key` comes after
  the tables.
- A model with a `String` `id` gets `id: :uuid` or `id: :string`. A key to it needs
  `primaryKey: "id"` and gets the same type.
- A polymorphic association has no foreign key. An association with another
  `primaryKey` than `id` gets a plain column: add its key with `AddForeignKey`.

In `operations`, name what Rails cannot derive. `AddForeignKey("posts", "users",
{})` uses the column `user_id`, and `Reference("parent", {foreignKey: true})` uses
the table `parents`. Write `column: "owner_id"` or `foreignKeyToTable: "posts"`.
Warning `RHX2047` reports a derived name that does not fit the model:

<!-- error: foreign-key-derived-column -->
```text
[RHX2047] @:railsMigration AddForeignKey from "todos" to "users" has no column option, so Rails uses the column "user_id", which "todos" does not have. Name the key column: column: "owner_id". ...
```

`-D reflaxe_ruby_strict_migration_keys` makes the report an error.
`externalTables` turns the check off for a table.

**After an upgrade.** Earlier releases wrote no foreign key for a `foreignKey`
option with another name, and a key to `parents` or to `accounts` for the two
other cases. Rails does not run a migration again, so your database does not
change when the Ruby of an old migration changes. A new database gets the right
key. To make both equal, add a migration:

<!-- unchecked: the names are an example; test:rails-model-contracts compiles these operations -->
```haxe
@:railsMigration({
	timestamp: "20261224000000",
	className: "RepairPostForeignKeys",
	knownModels: ["models.Post", "models.User"],
	externalTables: ["parents"]
})
class RepairPostForeignKeys extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([RemoveForeignKeyIfExists("posts", "parents")], []),
		AddForeignKey("posts", "posts", {column: "parent_id"}),
		AddForeignKey("posts", "users", {column: "owner_id"})
	];
}
```

`externalTables` lists `parents` because that table never existed. Before you add
a key, make sure that each row points at a row that exists. On SQLite, a key to a
missing table stops every insert into `posts`, so there the table can have no
rows.

The compiler sees that this migration adds the two keys, so it leaves them out of
the create migration. A new database then runs all migrations and gets each key
once. It also sees a migration that you wrote for an earlier release, and keeps
the old text of the create migration for it. It cannot see a repair that you wrote
in Ruby: remove the key with `if_exists: true` there before you add it.

Do not use `ifNotExists` for this. The SQLite adapter of Rails before 8.2 ignores
`if_not_exists` for a foreign key and for a check constraint, and adds a second
one without an error. The compiler warns about `AddForeignKey` and
`AddCheckConstraint` with `ifNotExists`, and about `AddReferenceIfNotExists` with
a foreign key (`RHX2062`). Remove the constraint first, which is the same on each
database:

<!-- source: test/fixtures/negative/rails_migrations/sqlite_existence/Main.hx -->
```haxe
Reversible([
	RemoveForeignKeyIfExists("posts", "users"),
	RemoveCheckConstraintIfExists("posts", "posts_title")
], []),
```

`-D reflaxe_ruby_strict_sqlite_existence` makes the report an error, and
`-D reflaxe_ruby_no_sqlite_migrations` turns it off.

An old migration that created an `integer` key column keeps that type.

To give a foreign key a name, replace it. Rails can roll this back, and
`db/schema.rb` lists one key:

<!-- source: test/fixtures/rails_migration_keys/src_haxe/migrations/NameOwnerForeignKey.hx -->
```haxe
RemoveForeignKeyExactly("posts", "users", {column: "owner_id"}, {}),
AddForeignKey("posts", "users", {column: "owner_id", name: "fk_posts_owner"})
```

A second `AddForeignKey` on the same column does not replace the first one. The
database then has two keys, and the compiler warns.

### Fill A New Column

`Backfill` gives a value to each row where a column is null. Use it to add a
required column to a table with rows:

```haxe
AddColumn("users", "email", StringColumn({})),
Backfill("users", "email", [TextPart("user-"), ColumnPart("id"), TextPart("@example.invalid")], {}),
ChangeNull("users", "email", false),
AddIndex("users", "email", {unique: true})
```

```ruby
BackfillUsers.where(email: nil).find_each do |row|
  row.update_columns(email: "user-#{row[:id]}@example.invalid")
end
```

- The compiler checks the table, the column, and each `ColumnPart`.
- One `ColumnPart` alone copies the value with its type. In a longer value, a
  null column gives no text.
- `BackfillUsers` is a small class inside the migration. The migration does not
  use the app model, so a later change of the model does not break it, and
  callbacks and validations do not run. `updated_at` does not change.
- Rails reads the rows in batches of 1000 by primary key, or `{batchSize: 200}`,
  and writes each row with one `UPDATE`. The table must have a primary key.
- A rollback does nothing: the values stay. In the example, the rollback of
  `AddColumn` removes the column. To do more, use `Reversible`.
- For a large table, put `Backfill` alone in a migration with
  `disableDdlTransaction: true`. Each row is then committed at once, so the
  migration does not lock all rows until its end. If it stops, run it again: it
  continues with the rows that have no value.
- For one constant value, `ChangeNullWithDefault` is enough. For a value that
  needs a calculation in the database, use `DataMigration`.

### Defaults

Rails never runs the text of a default as SQL, and never reads it as JSON. Write
the kind of default that you mean:

| Default | New column | Existing column |
| --- | --- | --- |
| A date or a time | `DateColumn({defaultValue: "2026-01-31"})` | `ChangeDefault("visits", "seen_on", NullDefault, StringDefault("2026-01-31"))` |
| The time or date of the insert | `DateTimeColumn({defaultSql: CurrentTimestamp})`, `DateColumn({defaultSql: CurrentDate})` | `ChangeDefault("visits", "seen_at", NullDefault, SqlDefault(CurrentTimestamp))` |
| A JSON value | `JsonColumn({defaultValue: "{}"})` | `ChangeDefault("visits", "data", NullDefault, JsonDefault("{}"))` |

- `CurrentTimestamp` and `CurrentDate` are the only SQL expressions. They run on
  SQLite, PostgreSQL, and MySQL. For another one, and for the current time of a
  `time` column, use `ExecuteSql(up, down)`.
- SQLite cannot add a column with an SQL default to a table that exists. Add the
  column without a default, and give it one with `ChangeDefault`. A `NOT NULL`
  column of a table with rows needs values first.
- MySQL accepts no JSON default in this form.
- A column of `models` has no SQL default in `@:railsColumn`. Add a
  `ChangeDefault` with `SqlDefault` to the `operations` of the migration.
- `ChangeNullWithDefault` writes its value to the rows that have none. It takes
  no `JsonDefault` or `SqlDefault`. Fill the rows with `Backfill` or
  `DataMigration` first.

The compiler reports a default that does not fit its column. For a new column it
is an error (`RHX2036`). For `ChangeDefault`, the compiler takes the column type
from the Haxe migrations, in timestamp order, and then from `knownModels`.
`StringDefault("CURRENT_TIMESTAMP")` on a date column (`RHX2036`) and
`StringDefault("{}")` on a JSON column (`RHX2042`) are warnings, because such a
migration compiled in earlier releases and can have run. Keep a migration that
has run, and set the right default in a new one: the new one ends the warning.
`-D reflaxe_ruby_strict_migration_defaults` makes the warnings errors.
`externalTables` turns the check off for a table.

### PostgreSQL, MySQL, and SQLite

`npm run test:migration-databases` runs one table of migrations on SQLite,
PostgreSQL 17, and MySQL 8.4 with Rails 8.1.4.1 and Ruby 3.4. For each row it
runs a hand-written Rails migration and the Ruby that RailsHx generates from
Haxe, each from the same baseline: up, a second up, a new row, down, and up
again. Both must leave the same dumped schema, database catalog, rows, and
recorded versions, or stop with the same error. The table is
`test/fixtures/migration_database_parity/scenarios.rb`.

"Proven" means equal to hand-written Rails on that database. "Refused" means
that Rails or the database stops both files with an error.

| Operation | SQLite | PostgreSQL | MySQL |
| --- | --- | --- | --- |
| Column types, limits, precision, literal defaults, comments on columns, `bigint` (`limit: 8` or a model `dbType`) | Proven, without comments | Proven | Proven |
| `defaultSql`; `ChangeDefault` with `SqlDefault` | Proven; `AddColumn` with `defaultSql` is refused | Proven | Proven |
| `JsonColumn` | Proven | Proven | Proven without a default; a literal default is refused |
| `JsonbColumn` | Refused in `CreateTable`; `AddColumn` runs | Proven | Refused |
| UUID primary key and reference | Proven | Proven | Refused |
| Change of type, `null`, or default; renames; exact removals; `Reversible`; bulk `ChangeTable` | Proven | Proven | Proven; a `text` column cannot keep a default |
| Plain, unique, and multi-column indexes; generated long index names | Proven | Proven | Proven |
| An explicit index name over the limit of the database | Refused | Refused | Refused |
| `using: gin`, `include`, `nullsNotDistinct` | Rails ignores them | Proven | Not covered |
| Concurrent index with `disableDdlTransaction` | Refused | Proven | Refused |
| Fulltext index and index prefix length | Refused | Refused | Proven |
| Invisible index | Refused | Refused | Proven |
| Foreign keys with `onDelete`/`onUpdate`; join tables | Proven | Proven | Proven |
| `deferrable`, `validate: false` on a foreign key | Rails ignores `validate` | Proven | Rails ignores both |
| Check constraints | Proven | Proven | Proven |
| `ValidateForeignKey`, `ValidateCheckConstraint` | Refused | Proven | Refused |
| Unique and exclusion constraints, with their guarded forms | Refused | Proven | Refused |
| Database enum types | Rails ignores them | Proven | Rails ignores them |
| Database schemas | Refused | Proven | Refused |
| `EnableExtension` | Not covered | Proven | Not covered |
| Table comments | Refused | Proven | Proven |
| A migration that stops part-way | Leaves nothing | Leaves nothing | Leaves the earlier operations |

Limits to know:

- MySQL has no DDL transaction. When a migration stops part-way, repair the
  schema by hand before you run it again.
- When a foreign key needs an index, MySQL creates one and keeps it after the
  key is removed. Add your own index on the column first.
- The `...WithDdl` operations and `indexLock` need a Rails version later than
  8.1.4.1. On 8.1.4.1, adding, changing, or renaming a column with DDL
  options stops with an `ArgumentError`. `RemoveColumnWithDdl` and
  `RemoveIndexWithDdl` are worse on some databases: Rails removes the object,
  ignores the option, and then stops the rollback with an `ArgumentError`.
- The DSL has no partial or expression index, array column, generated column, or
  enum-typed column, and no SQL default other than `CurrentTimestamp` and
  `CurrentDate`. Use `ExecuteSql(up, down)`.

The run does not cover MariaDB, other database or Rails versions, large
tables, locks, concurrent writes, or `structure.sql`. It does not prove models
or queries on PostgreSQL and MySQL.

To run it on your machine, start disposable servers and pass their URLs. The
check creates and drops one database, `hxruby_migration_parity`, on each:

```bash
HXRUBY_PARITY_POSTGRESQL_URL=postgresql://postgres:secret@127.0.0.1:5432/postgres \
HXRUBY_PARITY_MYSQL_URL=trilogy://root:secret@127.0.0.1:3306/mysql \
  npm run test:migration-databases
```

Without a URL the check says that it skipped that database. In CI, or with
`REQUIRE_MIGRATION_DATABASES=1`, a missing URL is a failure.

## Controller And HHX

```bash
bin/rails generate hxruby:controller Todos index show --templates
```

Creates a typed controller:

```haxe
package controllers;

import rails.macros.ControllerDsl.*;
import views.todos.IndexView;
import views.todos.ShowView;

// Add filters with `static final lifecycle = { beforeAction(requireLogin); };`.
@:railsController
class TodosController extends rails.action_controller.Base {
	public function index() {
		renderView(IndexView, {title: "TodosController#index"});
	}

	public function show() {
		renderView(ShowView, {title: "TodosController#show"});
	}
}
```

The generator does not change your routes. It prints the lines to add, for the
route file that your app has:

```text
[hxruby:controller] Add the routes to config/routes.rb, then run `bundle exec rake hxruby:gen:routes`:
  get "todos/index"
  get "todos/show"
```

`--routes none` prints nothing.

With `--templates`, it also creates typed HHX view classes:

```haxe
@:railsTemplate("controllers/todos/index")
class IndexView {
	public static function render(title:String):HtmlNode {
		return <main class="railshx-generated-view">
			<h1>${title}</h1>
			<p>This view is authored in typed Rails HHX and emitted as Rails ERB.</p>
		</main>;
	}
}
```

RailsHx-authored views are HHX source. ERB is compiler output. Rails consumes
the generated controller and `.html.erb` files through normal request/render
paths.

Failure example: missing template refs or wrong typed locals fail at Haxe compile
time instead of becoming late ActionView errors.

### Views Where Rails Looks For Them

The generated views of a controller go to `app/views/controllers/todos/`, and
those of a mailer to `app/views/mailers/user_mailer/`. This is the same in all 1.x
releases. The generated code names each template, so the location has no effect on
what runs. With `--rails-views`, new views go where Rails itself looks:

```bash
bin/rails generate hxruby:controller Todos index --templates --rails-views
bin/rails generate hxruby:scaffold Post title --rails-views
bin/rails generate hxruby:mailer User welcome --rails-views
```

| Generator | Without the option | With `--rails-views` |
| --- | --- | --- |
| Controller, scaffold | `app/views/controllers/todos/index.html.erb` | `app/views/todos/index.html.erb` |
| Mailer | `app/views/mailers/user_mailer/welcome.html.erb` | `app/views/user_mailer/welcome.html.erb` |
| Mailer in a namespace | `app/views/admin/notice_mailer/welcome.html.erb` | The same |

To use it for each new file of an app, add this line to `config/application.rb`:

```ruby
config.generators { |g| g.hxruby rails_views: true }
```

- `--no-rails-views` turns it off for one command. A Rake task has
  `RAILS_VIEWS=1`.
- The generator stops when the app has its own view at that path.
- To move a view of an earlier run, change the path in its `@:railsTemplate`. The
  next compile writes the new file and removes the old one.

For focused template work without generating a controller, use:

```bash
bin/rails generate hxruby:template controllers/todos/_card \
  --locals title:String,count:Int
```

The generated `CardView` has `render(title:String, count:Int)`. Each argument is
one local of the template.

This writes `src_haxe/views/controllers/todos/CardView.hx`, not ERB. The
generated source uses `@:railsTemplate("controllers/todos/_card")` and
`@:railsTemplateAst("render")`, so app authors keep editing typed HHX while the
compiler emits the Rails-native `app/views/controllers/todos/_card.html.erb`
artifact. Use this when Haxe owns the template. For existing Rails-owned ERB,
prefer adoption contracts such as `Template.existing("controllers/todos/card")`
instead of rewriting the file blindly.

Failure example: paths such as `../admin` or `controllers/todos/show.html.erb`
are rejected because generator-owned Haxe sources must map to checked Rails
template paths, not arbitrary filesystem writes.

## Haxe-Authored Rails Tests

```bash
bin/rails generate hxruby:test models/todo
bin/rails generate hxruby:test controllers/todos_request --type request
bin/rails generate hxruby:test models/todo --adapter=rspec
```

These commands create `test_haxe/**/*.hx` sources using the canonical
compiler-erased test DSL:

```haxe
@:railsTest("models/todo_haxe_test")
class TodoHaxeTest extends ModelTestCase {
	@:railsTests
	static function define():Void {
		test("generated model test works", () -> {
			truthy(true);
		});
	}
}
```

The class name includes the namespace: `models/admin/post` gives
`AdminPostHaxeTest`, as the scaffold does. Ruby has one class for each name, so two
tests with the class `PostHaxeTest` would stop Rails.

Minitest is the default adapter and emits `test/generated/**/*_test.rb`.
`--adapter=rspec` emits `@:railsTestAdapter("rails.rspec")` and compiles to
`spec/generated/**/*_spec.rb`. `--adapter=auto` chooses RSpec when the app has
`spec/rails_helper.rb`, `spec/spec_helper.rb`, or `rspec-rails` in
`Gemfile`/`Gemfile.lock`; otherwise it stays on Minitest. RailsHx does not
install RSpec: a generated spec requires `rails_helper`, so the app needs
`rspec-rails` and the files of `bin/rails generate rspec:install`.

Rails still runs the generated Ruby test:

```bash
bundle exec rake hxruby:test
bundle exec rake hxruby:test HXRUBY_TEST_ADAPTER=rspec
```

No app source imports a test class, so the build must name the test package.
The `build.hxml` from `hxruby:install` has the line
`--macro include("test_haxe")`, which compiles every test under `test_haxe/`.
If a build file does not have this line, the compile passes, writes no test
file, and `bin/rails test` runs nothing for the new test. `hxruby:test` prints
the line to add when it finds such a build file.

Generated RailsHx app and scaffold tests should use this Haxe-authored path by
default. Use it when the test benefits from typed model fields, route helpers,
request params, DeviseHx scopes, template refs, shared hooks, or other RailsHx
contracts. Keep vanilla Rails/Minitest tests first-class for Rails-owned
behavior, third-party gem runtime behavior, or cases where a plain Ruby test is
clearer; the choice is per test, not per app.

## Scaffold

```bash
bin/rails generate hxruby:scaffold City 'name:string!'
bin/rails generate hxruby:scaffold Trip 'title:string!' 'seats:integer!' 'city:references!'
bundle exec rake hxruby:compile
bin/rails db:migrate
bin/rails server
```

The scaffold writes what `rails generate scaffold` writes, in Haxe: the model, the
migration, a controller with the seven actions, the views, the routes, and tests.

| File | Content |
| --- | --- |
| `src_haxe/models/Trip.hx` | The columns, the reference, and a presence validation for each `!` |
| `src_haxe/migrations/CreateTrips.hx` | The table, with timestamps |
| `src_haxe/controllers/TripsController.hx` | `index`, `show`, `new`, `create`, `edit`, `update`, `destroy` |
| `src_haxe/views/trips/FormView.hx` | The form that the pages for a new trip and for a change share |
| `src_haxe/views/trips/TripView.hx` | One trip, on the list and on its own page |
| `src_haxe/views/trips/{Index,Show,New,Edit}View.hx` | The pages |
| `test_haxe/models/**`, `test_haxe/controllers/**` | A test of the model, and a request test for each action |

The create action redirects with a flash notice. When the trip is not valid, it
shows the form again with status 422, the values, and the messages:

<!-- scaffold: src_haxe/controllers/TripsController.hx -->
```haxe
	public function create() {
		var trip = Trip.build(tripParams());
		if (trip.save()) {
			redirectToLocation(Routes.tripPath(trip.id), {notice: "Trip was successfully created."});
		} else {
			renderView(NewView, {trip: trip, cities: cities()}, {status: Status.unprocessableEntity});
		}
	}
```

The generated test covers that case:

<!-- scaffold: test_haxe/controllers/TripsControllerHaxeTest.hx -->
```haxe
		test("shows why a trip is not saved", () -> {
			assertNoDifference(() -> Trip.count(), () -> {
				post(Routes.tripsPath(), {params: params(Trip, {title: ""})});
			});
			assertResponse(Status.unprocessableEntity);
			assertSelect("p", {text: "can't be blank"});
		});
```

### Inputs

| Field | Input |
| --- | --- |
| `string` | `<text_field>` |
| `text` | `<text_area>` |
| `integer`, `bigint`, `float`, `decimal` | `<number_field>` |
| `boolean` | `<check_box>` |
| `date`, `datetime`, `time` | `<date_field>`, `<datetime_field>`, `<time_field>` |
| `references` | `<select>` with the rows of the other model |
| `'enum{draft,published}'` | `<select>` with the values of the enum |

- The label of a row is its `name`, `title`, or `label` column, or else its first
  text column.
- The pages leave out a `json` column and a polymorphic reference, and the
  scaffold prints how to add them. The permit list does not have them either.
- A text area for a `json` column would save its text as one string, and nothing
  would check the keys. Declare the keys in the typedef of the column, add an input
  for each one, such as `<input name="trip[settings][color]" />`, and add the
  column to the permit list. See
  [JSON columns](railshx-controller-guide.md#json-columns).

### Options

- `--skip-controller` writes only the model, its migration, and its test. The
  scaffold also does that, and prints the reason, when it has no fields, when the
  app is API-only, or when the form has no input for a required field. With
  `--controller` these cases are errors.
- `--rails-views` writes the pages to `app/views/trips/`. See
  [Views where Rails looks for them](#views-where-rails-looks-for-them).
- `--hotwire` also sends each new record to the open list pages.
- `--skip-tests` writes no tests. `--test-adapter=rspec` or `TEST_ADAPTER=rspec`
  writes RSpec tests under `spec/generated/**`, not Minitest tests under
  `test/generated/**`.
- `--routes=haxe` is the default: the route goes into `AppRoutes.hx`. An app with
  its own `config/routes.rb` gets it there, as with `--routes=rails`.
  `--routes=snippet` writes instructions, and `--routes=none` only prints them.

### A Second Run

A second run of the same command changes nothing. When you changed a file of the
scaffold, the run stops before it writes a file, and names each changed file.
`--force` replaces them.

A second run with new fields also stops, because Rails does not run a migration
twice. The message has the command for the migration that adds the columns:

```text
src_haxe/migrations/CreateTrips.hx already makes the table trips with other columns, and Rails does not run a migration twice. Add the new columns with their own migration: bin/rails generate hxruby:migration AddPriceToTrips price:decimal. Then add the fields to the model. If no database has run it, use --force to write it again.
```

A scaffold of an earlier release had only `index` and `create`. If you did not
change its files, a second run replaces them with the new ones. `CreateView.hx`
stays, and you can delete it. A model without timestamps stays without them, and
the scaffold prints how to add them.

What runs: `REQUIRE_RAILS=1 npm run test:scaffold-cli` runs the generated tests of
Minitest scaffolds with `bin/rails test -v`, and the generated specs of an
RSpec scaffold with `bundle exec rspec` in an app with `rspec-rails` and the
files of `rails generate rspec:install`. That is the command that
`rake hxruby:test HXRUBY_TEST_ADAPTER=rspec` runs after its compile; the lane
does not run the rake task itself. It also checks the code on this page.
`npm run test:scaffold-browser` uses the pages of a plain, a `--hotwire`, and a
namespaced scaffold in Chromium: it creates, corrects, edits, and deletes a record.

### Files Of The Whole App

`build.hxml` and the route files belong to the whole app. The scaffold never
replaces them, also with `--force`. It adds the lines of the new pages, and prints
what it did:

```text
[rails:scaffold] Added `resources :trips` to config/routes.rb.
[rails:scaffold] Added the helpers of the new routes to src_haxe/routes/Routes.hx.
[rails:scaffold] Kept the existing build.hxml. The build already compiles the new classes.
```

- `AppRoutes.hx` and `Routes.hx` get the lines only when RailsHx wrote the file and
  you did not change it. After a change by hand the file stays as it is, and the
  scaffold prints the line to add.
- A `config/routes.rb` of Rails gets the route below the comment `# RailsHx pages
  (added by hxruby:scaffold).` Your own lines stay. If the file has no
  `Rails.application.routes.draw do` line, the scaffold prints the route to add.
- The scaffold does not change `build.hxml`. A build from an older version can
  have a main class that imports each class. The scaffold then prints the imports
  to add. To need no more imports, put the `AppSources.include` line of
  [App Sources Without A Main Class](#app-sources-without-a-main-class) in
  `build.hxml` and delete the main class.
- A build without the line `--macro include("test_haxe")` gets an import line
  for each test.

In an empty directory the scaffold writes its own `build.hxml`.

### App Sources Without A Main Class

Haxe compiles only the classes that something refers to. In a Rails app,
nothing refers to a migration, a mailer preview, or a controller that only
`config/routes.rb` names. This line of `build.hxml` compiles all of them:

```hxml
-cp src_haxe
--macro reflaxe.ruby.AppSources.include("src_haxe", ["client", "tools"])
```

The first argument is a class path of the build. The second one lists the
packages that this build does not compile: `client` is for the browser build,
and `tools` is for programs that you run with Haxe. The macro compiles each
file whose name starts with a capital letter, in the order of the names.

- The compile stops when the directory does not exist or is not a class path.
- Every file in the directory must compile, also a class that nothing uses. Put an unfinished file in an
  excluded package, or delete it.
- The cost is small. In an app with 160 classes, a cold build takes 3.6 seconds,
  and 3.3 seconds with a list of the same classes. A build on the compile server
  takes 1.3 and 1.2 seconds.
- The line does not replace `-dce full`. It keeps the classes that it names,
  and Haxe still removes unused code from libraries.
- `bin/rails generate hxruby:install --main Boot` also writes an empty main
  class and a `-main Boot` line, for a build that needs one.
- An older app with a main class continues to work. You can use both.

## Adopt Existing Rails Code

Schema discovery:

```bash
bin/rails generate hxruby:adopt --schema --discover
bin/rails generate hxruby:adopt --schema --models Todo,User
```

Creates typed Haxe model contracts from `db/schema.rb` without translating old
migrations or rewriting Rails-owned models. The form of each contract follows
the owner of the Ruby model file:

| `app/models/<model>.rb` | Generated Haxe | Compile output |
| --- | --- | --- |
| Exists and is not RailsHx output | `@:railsModel("table") extern class Model` (Rails-owned model contract) | No model file. The Ruby file is not changed and not listed in `.railshx/manifest.json`. |
| Missing, or RailsHx output (generated header or manifest entry) | `@:railsModel("table") class Model` | `app/models/<model>.rb` |

A model in a namespace, such as `Admin::Post` for the table `admin_posts`, goes to
`models.admin.Post`. A `json` or `jsonb` column gets a typedef without keys, for
example `PostMeta`. Declare the keys that your code reads.

See [Rails-owned models](railshx-gradual-adoption.md#rails-owned-models) for
what the `extern` contract accepts and rejects.

Migration-history report:

```bash
bin/rails generate hxruby:adopt --migrations --discover
```

Reports source digests, migration timestamps/classes and versions, transaction
markers, body forms, comment counts, RailsHx ownership, the first unsupported
structural construct, duplicate collisions, and why current-schema adoption is
preferred for typed model contracts. The report rejects unsafe or unbounded
files and never executes migration source.

One admitted Rails-owned migration can also be prepared for review without
application writes. This command needs
`gem "prism", "1.9.0", group: :development` in the application Gemfile;
`hxruby` does not install Prism:

```bash
bin/rails generate hxruby:adopt \
  --migrations \
  --from db/migrate/20260824000000_add_status_to_widgets.rb \
  --dry-run

bundle exec rake hxruby:gen:adopt \
  MIGRATIONS=1 \
  FROM=db/migrate/20260824000000_add_status_to_widgets.rb \
  DRY_RUN=1
```

This command accepts only the closed grammar and operation catalog in the
[`migration adoption authority contract`](railshx-migration-adoption-authority.md).
It renders Haxe, compiles it through the installed Ruby target in a temporary
directory, reparses the generated Ruby, and requires exact normalized operation
parity. It prints the Haxe source, byte identities, omissions, and Ruby diff.
It does not run either migration, modify the application, or transfer ownership.
Rails files remain authoritative.

The reviewed migration can then move to RailsHx ownership. The transfer needs
the four identity values of the report and refuses `--force`:

```bash
bin/rails generate hxruby:adopt \
  --migrations \
  --from db/migrate/20260824000000_add_status_to_widgets.rb \
  --transfer \
  --candidate <candidate> \
  --source-sha256 <source-sha256> \
  --haxe-sha256 <haxe-sha256> \
  --generated-ruby-sha256 <generated-ruby-sha256>

bin/rails generate hxruby:adopt --migrations --recover
```

The transfer derives each value again and stops before any write when one
differs. It then writes `src_haxe/migrations/<Class>.hx`, replaces the Rails
migration with the reviewed generated Ruby, and records both in
`.railshx/manifest.json` as one journaled operation. `--recover` completes or
rolls back a transfer that a crash interrupted. Add the printed
`import migrations.<Class>;` to the main class, if the build has one, so each compile emits the same
migration bytes. From then on, a compile that would change those bytes or no
longer emit the migration stops with `RHX2025`, and `hxruby:clean` keeps the
migration; see [Compiler drift](railshx-migration-adoption-authority.md#compiler-drift).
When new generated Ruby is intended, for example after a compiler upgrade,
`bin/rails generate hxruby:adopt --migrations --from <file> --review-rewrite`
checks it without writing: it prints the
`-D railshx_rewrite_transferred_migration=<sha256>` define only when the new
Ruby performs the recorded operations (see
[Rewrite review](railshx-migration-adoption-authority.md#rewrite-review)).
The
[`ownership transfer contract`](railshx-migration-adoption-authority.md#ownership-transfer)
lists every check, the journal, and the recovery rules.

Ruby/ERB seams:

```bash
bin/rails generate hxruby:adopt \
  --service LegacyPriceFormatter \
  --template legacy/badge \
  --locals label:String,tone:String
```

Generates checked Haxe wrappers around existing Ruby services and Rails-owned
ERB partials so Haxe code can consume them safely during gradual migration.

RBS-backed Ruby service:

```bash
bin/rails generate hxruby:adopt \
  --service RbsPriceFormatter \
  --rbs sig/rbs_price_formatter.rbs
```

The generator canonicalizes the explicit RBS file inside the app root and
parses it without executing Ruby. Supported positional scalar, nilable,
`Symbol`, and recursive `Array<T>` signatures produce precise constructors,
instance methods, and class methods. Unsupported types/shapes and overloads
omit the whole method with a review marker instead of becoming `Dynamic`.
Missing files, symlink escapes, malformed structure, and unsafe paths fail
closed.

YARD-documented Ruby service:

```bash
bin/rails generate hxruby:adopt \
  --service Billing::PriceFormatter \
  --yard app/services/billing/price_formatter.rb
```

This lane parses the checked Ruby source without executing it. Immediately
preceding typed `@param`/`@return` tags can produce constructors, instance
methods, and class methods with precise scalar, nilable, Boolean, and
`Array<T>` Haxe types. Unsupported types or argument shapes, missing tags, and
name mismatches omit that method with a review marker; they never silently
become `Dynamic`. `--yard` requires an explicit `--service`, and missing,
unsafe, or unparseable files fail closed. When inputs overlap, service metadata
precedence is RBS, then YARD, then shape-only `--service-source` inference. See
[Gradual Adoption](railshx-gradual-adoption.md) for the exact first subset.

Installed generic gem with automatic YARD selection:

```bash
bin/rails generate hxruby:adopt --gem some_gem --discover
bin/rails generate hxruby:adopt --gem some_gem --write contracts
```

Bundler owns the gem root and runtime. The generator canonicalizes the resolved
`lib` tree, rejects symlink escapes, and parses Ruby without loading it.
Discovery identifies constants with actual YARD signature tags. On write, a
YARD-backed constant is strict precise-or-omitted across reopened files, so no
uncertain signature is widened to `Dynamic`; constants without signature tags
remain visibly review-marked Ruby-shape skeletons. The generated
`docs/railshx/gems/<gem>.md` file records the metadata source chosen for every
emitted constant.

Failure examples: missing `db/schema.rb`, `structure.sql` input, unsafe paths,
unconventional table/column names, Haxe field-name collisions, unknown DB types
without `--allow-dynamic`, and non-owned output collisions fail closed.

## Health, Clean, And CI

Use non-mutating diagnostics while developing:

```bash
bundle exec rake hxruby:doctor
```

Use generated-artifact checks in CI:

```bash
bundle exec rake hxruby:check CLIENT=1 ROUTES=1 ZEITWERK=1
```

`hxruby:check` accepts edits to the files that a generator wrote for you to
edit: Haxe/HHX sources, `.hxml` files, `.haxerc`, `hxformat.json`, `AGENTS.md`,
`CLAUDE.md`, and docs. It prints one `INFO` line with the number of edited and removed files. It
fails when a compiled Ruby, ERB, migration, or route file was edited by hand.

Remove only the compiled output:

```bash
bundle exec rake hxruby:clean DRY_RUN=1   # list the files, remove nothing
bundle exec rake hxruby:clean
```

`hxruby:clean` keeps the generator-written sources and config, so
`bundle exec rake hxruby:compile` restores the removed files. See
[Scaffolds And Generated Output](railshx-generated-artifact-ownership.md#scaffolds-and-generated-output).

Repository gates that keep these docs honest include:

```bash
npm run test:rails-generators
npm run test:model-generator
npm run test:migration-generator
npm run test:controller-generator
npm run test:scaffold-cli
npm run test:rails-adopt-generator
npm run test:yard-adopt-generator
npm run test:negative
npm run test:todoapp-playwright
```

The focused examples are:

- `examples/todoapp_rails`: canonical RailsHx dogfood app.
- `examples/rails_interop_app`: mixed Ruby/ERB adoption.
- `examples/rails_routes_dsl`: Haxe-owned route DSL snapshot fixture.
