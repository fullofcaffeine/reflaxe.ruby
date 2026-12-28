# Getting Started

This guide contains the setup and compiler details intentionally kept out of
the project README. Start with the source checkout when evaluating the current
stable `1.x` release line; packaged installation is covered in
[Packages And Installation](packages-and-installation.md). Packages are
distributed through GitHub Releases only.

## Choose An Adoption Direction

- **Haxe-first:** use Haxe as the normal source language for a Ruby library or
  CLI, or for a Rails application. Start with the smallest
  Ruby program, then use the text-report library/CLI for a complete non-Rails
  workflow. For Rails, the todo application shows nearly all owned app source in
  Haxe/HHX.
- **Ruby-first:** keep an existing Ruby or Rails system authoritative and add a
  typed component or boundary. Start with Ruby interop or the gradual-adoption
  example below.

Both paths emit ordinary Ruby artifacts and use the normal Ruby runtime and
ecosystem. Haxe-first minimizes day-to-day Ruby authoring, but target-level Ruby
knowledge remains useful for gem integration, operations, and debugging.

## Prerequisites

The exact supported versions live in the
[Compatibility Matrix](compatibility-matrix.md). The current CI baseline is:

- Haxe `4.3.7`
- Node.js `>= 22.14.0` with npm `>= 10.9.2`. Node 22 and Node 24 are the tested
  lines; canonical release jobs use Node `22.23.1` with npm `10.9.8`
- MRI Ruby `3.3`, `3.4`, or `4.0`; Ruby `3.3` is transitional and the local
  development pin uses primary Ruby `3.4.10`
- Rails `8.1` for RailsHx workflows; canonical CI locks Rails `8.1.4.1`, while
  other Rails lines remain permitted but unverified

The Rails examples also need the generated app bundles. The mandatory Rails
runtime task installs them when needed.

You do not install Haxe separately. `npm install` fetches the pinned Haxe
`4.3.7` through lix; on a fresh checkout, run it as `npx haxe`. CI verifies
Ubuntu 24.04 on x86_64 with SQLite. macOS works in practice for development
but has no CI lane; see the matrix for the other unverified platforms.

## Try The Smallest Ruby Program

From a source checkout:

```bash
npm install
npm run hello
```

The command compiles [`examples/hello_world/Main.hx`](../examples/hello_world/Main.hx)
into `test/.generated/hello/ruby` (Git ignores that directory). It prints the
generated `main.rb`, runs it with `ruby`, and prints the program output:
`Hello from reflaxe.ruby`. If Ruby is not on your `PATH`, the command prints
the generated file and then tells you that the program did not run.

Then break it. In `examples/hello_world/Main.hx`, change `puts` to `putz` and
run `npm run hello` again. The compile stops with
`Main.hx:19: characters 3-7 : Unknown identifier : putz`<!-- error: puts-typo -->, and no Ruby runs.

For a Rails controller, run `npm run hello:rails`. It compiles the server
source of the todo application and prints the generated
`app/controllers/todos_controller.rb`.

`npm run test:hello-world` is the test for the same example. It prints nothing
when it passes: it compares real stdout with the committed fixture, the Haxe
interpreter, and the `portable` profile.

Pure-Ruby output carries support code: besides `main.rb`, this one-line
program emits Haxe standard-library shell files, a loader, and the `hxruby`
helper. Rails output is leaner; see [Try RailsHx](#try-railshx).

## What To Expect

**A compile takes seconds.** The Ruby compiler is not a prebuilt binary. It is
Haxe source that runs in the Haxe macro interpreter, so each direct `haxe` run
parses and types the compiler, the standard library, and your program again.

| Compile | Time |
| --- | --- |
| Direct compile of `examples/hello_world` | about 3 to 5 s |
| Direct compile of the todo application server source | about 5 to 10 s |
| Rebuild of that source in a development watcher, after one file changed | about 1.3 to 2.0 s |

The watchers (`hxruby:dev`, `hxruby:watch`, `rake todoapp:dev`) start a Haxe
compile server (`haxe --wait`) and keep it in memory, so a rebuild does only
the work for what changed. On a busy machine all of these times increase; one
measured watcher run took about 3 s for each rebuild.

The todo application rows come from [Performance Viability](performance.md),
which gives the method, the machine, and the limits of each number. The
hello-world row is two local runs of `npm run hello` on an Apple Silicon
laptop on 2026-12-04; it is not a benchmark. These are observations, not a
performance promise. One-shot commands, tests, CI, and production builds
always compile directly. [Managed Compile Server](railshx-development-loop.md#managed-compile-server)
describes the server, its fallback, and `HXRUBY_NO_SERVER=1`.

## Haxe Versions

Only Haxe `4.3.7` is supported and tested. `npm install` pins it for this
checkout, and `hxruby:doctor` checks it in a Rails application.

Haxe 5 is not supported yet, and there is no date for it. No CI job runs the
compiler on a Haxe 5 build. Support needs at least:

- the compiler and the vendored Reflaxe to compile on Haxe 5, with a CI lane
  that proves it;
- a decision on the Haxe 5 dynamic platform configuration
  (`--custom-target`). With it, the typer accepts `null` for a plain `Int`,
  `Float`, or `Bool`, and an `inline` parameter default also replaces a null
  argument. Bead `haxe_ruby-jlqg.61` tracks that change, and
  [Ruby Profiles](profiles.md#null-and-basic-types) describes the behavior on
  Haxe 4.3.7.

Until then, stay on Haxe 4.3.7.

For a multi-file Haxe-first library and CLI with filesystem input, typed JSON,
failure exit codes, and a handwritten Ruby caller, run:

```bash
npm run test:rubyhx-cli
```

See [`examples/rubyhx_cli`](../examples/rubyhx_cli). The Haxelib package gate
also installs the current candidate ZIP into an isolated repository and compiles
that project through `-lib reflaxe.ruby`.

Run the broad default suite with:

```bash
npm test
```

## Compile A Haxe Entrypoint Directly

Set `ruby_output`, include the compiler and vendored Reflaxe source, load the
bootstrap/init macros, and select the Haxe main class:

```bash
haxe \
  -D ruby_output=out/ruby \
  -D reflaxe_runtime \
  -cp src \
  -cp examples/hello_world \
  -cp vendor/reflaxe/src \
  --macro "reflaxe.ruby.CompilerBootstrap.Start()" \
  --macro "reflaxe.ruby.CompilerInit.Start()" \
  -main Main

ruby out/ruby/main.rb
```

A direct compile takes several seconds. Use `npx haxe` when `haxe` is not on
your `PATH`. [Performance](performance.md) describes the compile-server recipe
for a faster edit loop.

For an installed Haxelib-compatible package, use `-lib reflaxe.ruby` instead of
source-checkout classpaths and macro wiring. See
[Haxelib Packaging](haxelib-packaging.md) for the exact consumer form.

## Compiler Defines

- `ruby`: injected automatically so application/library code can use
  conventional `#if ruby` target branches.
- `ruby_output=<dir>`: generated Ruby output directory.
- `reflaxe_runtime`: emits/copies required `hxruby` helpers.
- `reflaxe_ruby_profile=ruby_first|portable`: selects the semantic profile.
  `ruby_first` is the default; `idiomatic` remains a compatibility alias.
- `railshx_force_output_ownership`: lets one compile replace files at emitted
  paths that the compiler did not write, in Rails mode and in pure Ruby output.
  Without it such a file stops the compile (`RHX2020`, `RHX2038`). Use it once
  on the command line, not in an `.hxml` file (see
  [Pure Ruby output](railshx-generated-artifact-ownership.md#pure-ruby-output)).
- `reflaxe_ruby_strict_output_ownership`: in pure Ruby output, makes the
  `RHX2038` warning an error. The compiler prints the warning when it replaces
  a file that has no generated header but can still be old compiler output. A
  file that is certainly hand-written is always an error.
- `reflaxe_ruby_rails`: enables Rails output. The default layout is
  Rails-native: models, controllers, views, migrations, and routes go to
  `app/models`, `app/controllers`, `app/views`, `db/migrate`, and
  `config/routes.rb`. Generated support code goes to
  `app/lib/railshx/generated`, and runtime helpers to
  `app/lib/railshx/runtime`.
- `reflaxe_ruby_rails_layout=rails_native|legacy_haxe_gen`: selects the Rails
  layout. `legacy_haxe_gen` is the older layout that writes everything under
  `app/haxe_gen` and emits an autoload initializer. Keep it only for apps that
  already use it.
- `reflaxe_ruby_rails_output_root=<path>`: chooses a safe relative output root
  for the legacy layout, including engine/plugin layouts. Setting it without
  `reflaxe_ruby_rails_layout` selects the legacy layout.
- `reflaxe_ruby_source_map`: gives pure Ruby output a map from Ruby lines to
  Haxe lines. Rails output has one without a define, and
  `reflaxe_ruby_no_source_map` turns it off. See
  [Haxe Lines In Ruby Errors](debugging.md#haxe-lines-in-ruby-errors).
- `reflaxe_ruby_strict_examples`: rejects raw `__ruby__` injection in repository
  examples and snapshots.
- `reflaxe_ruby_strict`: rejects raw `__ruby__` injection in user/project
  sources.
- `reflaxe_ruby_strict_types`: makes `Dynamic`, `Any`, an unchecked `cast`,
  `untyped`, `Reflect` access by name, and `js.Syntax.code` a compile error
  (`RHX2048`) in the source of the app, for Ruby and for browser code. See
  [Strict Types For App Code](strict-types.md).
- `reflaxe_ruby_strict_policy=auto|on|off`: controls the strict boundary policy.
- `reflaxe_ruby_strict_erased_values`: in Rails mode, makes a runtime use of a
  class that has no Ruby constant (a view, routes, migration, test, or mailer
  preview class) a compile error. The default warning `RHX2076` also covers
  `Std.isOfType`, checked casts and typed catches that need such a class.
  The same define covers a class under `rails.*` when Ruby would name it.
  RailsHx writes none of them, so an application class in such a package, or a
  RailsHx function that is stored and not called, has no Ruby constant. A class
  with `@:native` or an extern class names real Ruby code and is not reported.
  Without the define the compiler prints a warning.
  The error becomes the default in the next major release.
- `reflaxe_ruby_strict_duplicate_foreign_keys`: in Rails mode, makes a second
  foreign key on the same column a compile error. The compiler replays the
  foreign keys of all `@:railsMigration` classes in timestamp order and
  reports a column that still has two after the last migration. Without the
  define it prints a warning, because an existing app can hold such a pair in
  migrations that have already run. A new migration that removes the keys and
  adds one back ends the report.
- `reflaxe_ruby_strict_migration_tables`: in Rails mode, makes a misspelled
  table name in a `@:railsMigration` without `models` or `knownModels` a
  compile error (`RHX2013`). Such a migration has no table check, so the
  compiler compares its table names with the tables of the `@:railsModel`
  classes, the tables that Haxe migrations create, and the `externalTables`
  entries, and reports a name that is one edit away from one of them, such as
  `"userz"` for `"users"`. Without the define it prints a warning, because a
  Rails-owned table can have such a name; list it in `externalTables`.
- `reflaxe_ruby_strict_migration_ownership`: in Rails mode, stops
  `-D railshx_force_output_ownership` from replacing a Rails-owned
  `db/migrate/` file (error `RHX2020`). Without it the force define still
  replaces the file, as in earlier releases, and prints `RHX2020` as a
  deprecation warning. A Rails-owned migration has already run in deployed
  databases; move it with the reviewed, digest-bound
  `bin/rails generate hxruby:adopt --migrations --transfer` (see
  [Ownership transfer](railshx-migration-adoption-authority.md#ownership-transfer)).
- `railshx_rewrite_transferred_migration=<sha256>`: in Rails mode, lets one
  compile write new generated Ruby for a migration that a reviewed transfer
  moved to RailsHx. Without it, a compile that would change, replace, or drop
  a transferred migration stops with `RHX2025`. The value is the digest of
  the new Ruby that the error reports (several separated by commas). Check
  the change first with
  `bin/rails generate hxruby:adopt --migrations --from <file> --review-rewrite`,
  which prints the define only when the new Ruby performs the recorded
  operations, and remove the define afterwards (see
  [Compiler drift](railshx-migration-adoption-authority.md#compiler-drift)).
- `reflaxe_ruby_strict_sqlite_cascade_rebuilds`: in Rails mode, makes a
  migration operation that rebuilds a table on SQLite while an
  `onDelete: Cascade` or `onDelete: Nullify` foreign key points at it a
  compile error (`RHX2014`). Inside the migration transaction the rebuild
  deletes or nullifies the child rows; see
  [SQLite table rebuilds](railshx-generator-workflows.md#sqlite-table-rebuilds-and-on-delete-actions).
  Without the define it prints a warning.
- `reflaxe_ruby_strict_migration_defaults`: in Rails mode, makes a migration
  default that does not fit its column a compile error:
  `ChangeDefault(..., StringDefault("CURRENT_TIMESTAMP"))` on a date or time
  column (`RHX2036`), which leaves the column without a default, and
  `StringDefault("{}")` on a JSON column (`RHX2042`), which stores a JSON string.
  Without the define the compiler prints a warning. See
  [Defaults](railshx-generator-workflows.md#defaults).
- `reflaxe_ruby_strict_migration_keys`: in Rails mode, makes a migration that
  leaves the column or the table of a foreign key to Rails, when Rails derives
  the wrong one, a compile error (`RHX2047`). Without the define it prints a
  warning. See
  [Foreign keys](railshx-generator-workflows.md#foreign-keys).
- `reflaxe_ruby_strict_migration_models`: in Rails mode, makes two faults of a
  table that `models: [...]` creates a compile error: a `unique: true` column
  without a unique index (`RHX2060`), and a later migration that removes or
  renames a column that a new database never gets (`RHX2061`). Without the
  define it prints a warning. See
  [Tables from models](railshx-generator-workflows.md#tables-from-models).
- `reflaxe_ruby_strict_sqlite_existence`: in Rails mode, makes `ifNotExists` on
  a foreign key or a check constraint a compile error (`RHX2062`), because Rails
  before 8.2 ignores it on SQLite. Without the define it prints a warning.
- `reflaxe_ruby_strict_view_roots`: makes `Template.existing`,
  `Component.existing`, or `StreamTarget.existing` a compile error (`RHX2015`)
  when it finds its Rails ERB file only outside the project, for example in an
  `app/views` directory above the compiler working directory. These references
  look for `app/views` and `rails/app/views` from the source file up to the
  working directory, in the working directory, and in the `ruby_output` Rails
  app. Earlier releases also looked in every parent directory, so without the
  define a file found only there still compiles with a warning.
- `reflaxe_ruby_strict_model_column_types`: in Rails mode, makes a model column
  without a precise type a compile error (`RHX2016`). Such a column accepts
  any value in the typed criteria and field refs: a `@:railsColumn` declared
  without a type whose initializer is not a literal, or a column of an
  associated model that RailsHx reads from its source file and whose type the
  file neither imports nor writes with its full path, for example a type named
  only by an `import.hx`. RailsHx reads the file only when an interface of that
  model has a build macro, as `DeviseResource` has.
  Without the define the compiler prints a warning.
- `reflaxe_ruby_strict_model_table_names`: in Rails mode, makes a bare
  `@:railsModel` a compile error (`RHX2050`) when Rails has another plural for
  the class. RailsHx adds an `s` to such a name, so `Category` uses `categorys`.
  Without the define the compiler prints a warning and keeps that table. See
  [Names](railshx-generator-workflows.md#names).
- `reflaxe_ruby_strict_date_columns`: in Rails mode, makes a `@:railsColumn` of
  the Haxe type `Date` a compile error (`RHX2051`). Rails returns a `ruby.Date`
  or a `rails.active_support.TimeWithZone`, so `getTime()` fails when the code
  runs. Without the define the compiler prints a warning.
- `reflaxe_ruby_strict_test_values`: makes an `includes` or `notIncludes` in a
  Haxe-authored test a compile error (`RHX2053`) when the value has another type
  than the collection and the test can still pass. Without the define the compiler
  prints a warning. A test that never passes is an error in each case.
- `reflaxe_ruby_strict_resource_names`: in Rails mode, makes `resource(Model)`
  in Haxe routes a compile error (`RHX2052`) when its name is not the singular
  of Rails. RailsHx only removes the last `s` of the table, so `Person` gives
  the URL `/people`. Without the define the compiler prints a warning and keeps
  the URL. Write `resourceName("person")` to choose the name.
- `reflaxe_ruby_strict_model_criteria`: in Rails mode, makes a query criteria
  call (`where`, `whereNot`, `rewhere`, `findBy`, `exists`) on a model that
  declares no `@:railsColumn` a compile error. Without columns the compiler
  cannot check a criteria field, so by default such a model keeps the
  `Dynamic` criteria of earlier releases and gets warning `RHX2017`. With the
  define its criteria are `rails.active_record.UndeclaredCriteria`, which
  accepts no object. Declare the columns that Haxe code queries.
- `reflaxe_ruby_strict_associations`: in Rails mode, makes an association
  mistake that Rails does not report a compile error (`RHX2045`): an
  `inverseOf` that leads to a third model, a `touch: true` whose target has no
  timestamps, and a `through` name that Rails can only resolve with an
  inflection of the app. Without the define the compiler prints a warning. See
  [Model Metadata Diagnostics](railshx-query-guide.md#model-metadata-diagnostics).
- `reflaxe_ruby_strict_rails_owned_models`: in Rails mode, makes
  `@:railsClassMacro` or `@:devise` on an `extern` `@:railsModel` a compile
  error (`RHX2046`). RailsHx emits no Ruby for such a model, so the class macro
  must be in the Ruby model file. Without the define the compiler prints a
  warning.
- `reflaxe_ruby_strict_slots`: makes a `String` used as a
  `rails.action_view.Slot` a compile error, and a `<component>` slot local
  other than `Slot.content()` too. Earlier releases declared `Slot` over
  `Dynamic`; without the define a `String` still converts, with a deprecation
  warning. Write `Slot.text(value)` for a `<partial>` slot local and
  `Slot.content()` for a `<component>` slot. In a `<component>` call the
  compiler passes the captured children and ignores any other value; without
  the define such a value is a warning.
- `reflaxe_ruby_strict_component_locals`: makes every mismatch between the
  `locals` of a `Component.of(...)` call and the locals type of the view a
  compile error (`RHX2009`). Without the define, only a missing local that the
  view reads on every render is an error. A local that the view does not
  declare, a value of another type, or a missing local that the view does not
  always read is a warning, because Rails can render that call and earlier
  releases accepted it. See
  [Locals Checks](railshx-components-guide.md#locals-checks).
- `reflaxe_ruby_strict_rails_load_cycles`: makes it an error when static
  initializers of Rails application classes always need each other.
- `reflaxe_ruby_strict_undeclared_locals`: makes a local that a
  `ViewMacro.renderTemplate*` or `MailerMacro.mail*` call passes and the view
  does not declare a compile error (`RHX2009`). Without the define it is a
  warning, because Rails ignores such a local and earlier releases accepted it.
  A local that the layout view of the render declares is not reported.
- `reflaxe_ruby_strict_turbo_streams`: makes the two compatibility
  conversions of Turbo Stream actions compile errors: markup in
  `render({turboStream: "..."})`, which Rails sends unescaped (write
  `TurboStream.unchecked(markup)` to keep it), and a `TurboStream` action used
  as a `String`. Without the define both compile with a deprecation warning.
- `reflaxe_ruby_strict_render_locals`: makes a hand-written
  `render({template: "path", locals: {...}})` a compile error. Nothing checks
  such locals against a template, so without the define the object still
  converts with a deprecation warning that names
  `ViewMacro.renderTemplate(this, Template.of(View), {...})`. Write
  `RenderLocals.unchecked({...})` to keep the unchecked render explicitly.
- `reflaxe_ruby_strict_mail_render_locals`: the same rule for a mailer: makes
  a hand-written `render({template: "path", locals: {...}})` in a
  `@:railsMailer` a compile error. Without the define the object still
  converts with a deprecation warning that names `MailerMacro.mailHtml`,
  `mailText`, and `mailMultipart`. Write `MailRenderLocals.unchecked({...})` to
  keep the unchecked render explicitly.
- `reflaxe_ruby_strict_event_names`: makes a `String` used as a
  `rails.active_support.EventName` a compile error. Such a name has no payload
  type, so a misspelled event name compiles. Without the define it converts, as
  in earlier releases. Declare each event once, for example
  `static inline final shipped:EventName<Payload> = EventName.named("todo.shipped");`.
- `reflaxe_ruby_strict_session_values`: makes the `String` keys of
  `session()` (`session().get("userId")`, `set`, `delete`) compile errors, and
  the session no longer a `KeyValueStore<Dynamic>`. Earlier releases typed the
  session values as `Dynamic`; without the define those calls compile with a
  deprecation warning and emit the same Ruby. Declare each key once with the
  `SessionKey` factory for its value type, for example
  `static inline final userId = SessionKey.int("user_id");`, and call
  `session().get(userId)`. See the
  [controller guide](railshx-controller-guide.md#stores-request-response-and-status).

  These five deprecation defines (`slots`, `turbo_streams`, `render_locals`,
  `mail_render_locals`, `session_values`) are one per surface on purpose: each
  turns one deprecation warning of a typed RailsHx surface into an error, so
  an app can adopt them one at a time. The warnings are Haxe deprecation
  warnings (`WDeprecated`), except the `<component>` slot value warning,
  which the compiler prints; the errors become the default in the next major
  release.
- `reflaxe_ruby_strict_public_artifact_variables`: in Rails mode, makes a
  public instance variable with a public writer of a controller, mailer, or
  ActionCable channel a compile error (`RHX2033`). Rails runs each public
  method of these classes by name, so the writer `name=` is an action: a
  route, a call on the mailer class, or a client `perform` can replace the
  value. Without the define the compiler prints a warning and keeps the
  public `attr_accessor`, as in earlier releases. Declare the variable
  without `public`, or with `(default, null)`, and its accessor is a private
  Ruby method (see the
  [controller guide](railshx-controller-guide.md#instance-variables)).
- `reflaxe_ruby_strict_view_state`: makes `++`, `--`, and an assignment in an
  HHX expression a compile error (`RHX2037`). Without the define the compiler
  prints a warning, and the generated Ruby changes the value as Haxe does (see
  [typed views](railshx-typed-views.md#a-view-does-not-change-state)).
- `reflaxe_ruby_strict_url_origins`: makes a URL in HHX that leaves its host
  open a compile error (`RHX2041`): `"https://example.com" + value`, where a
  value such as `.evil.example` changes the host; `Routes.rootPath() + "/notes"`,
  which gives `//notes`; `SafeUrl.checked(value)` in a frame or an embedded
  document; a `SafeUrl` of unknown source in a stylesheet or another place that
  loads page content; a `String` value for a route whose path starts with a glob
  (`/*page`); a `String` target in `<meta http-equiv="refresh">`; and a `String`
  in an SVG animation whose `attributeName` is `${...}`. Without the define the compiler prints a
  warning. See [typed views](railshx-typed-views.md#the-host-of-a-url).
- `reflaxe_ruby_no_sqlite_migrations`: turns the `RHX2014` and `RHX2062` checks
  off, for an app that never runs its migrations on SQLite. PostgreSQL and MySQL change a
  table in place.
- `reflaxe_ruby_namespace_root=<Module>`: in pure Ruby output, declares every
  generated type, package module, and the `hxruby` runtime below one Ruby
  module, for example `MyLib::Main`, `MyLib::Std`, `MyLib::Haxe::Ds::StringMap`
  and `MyLib::HXRuby`, and leaves `$LOAD_PATH` unchanged. Without it they are
  top-level constants (`::Std`, `::Type`, `::Haxe`, `::Ruby`, `::HXRuby`).
  Rails output rejects the define. See [Output Namespace](#output-namespace)
  and [Two Outputs In One Process](#two-outputs-in-one-process).
- `reflaxe_ruby_prune_type_shells`: in pure Ruby output, writes the empty
  module of a Haxe abstract (`Int`, `Dynamic`, `haxe.ds.Map`) only when the
  generated code names it, and writes no abstract implementation class that
  has no members. See [Output Namespace](#output-namespace).
- `reflaxe_ruby_prune_reflection_metadata`: in pure Ruby output, leaves out
  the `__hx_name` and `__hx_fields` methods of every class when no code that
  can run reads them. See [Reflection Metadata](#reflection-metadata).
- `reflaxe_ruby_single_array_stringify`: in both profiles, skip the second
  text conversion when printing or stringifying a direct `Array.toString()`
  result. See [Text Of Values](profiles.md#text-of-values).
- `reflaxe_ruby_string_key_structures`: you promise that every structure
  that reaches generated code is a Hash with the String keys of a Haxe object
  literal (`{"title" => "x"}`) or a value that the compiler recognizes, such
  as an object of a class with those fields. The compiler then reads and
  writes the fields of a structure that only an object literal can make with
  a Hash index (`draft["title"]`). Without it every structure field goes
  through a helper such as `HXRuby.value_field`, which also finds Symbol keys
  (`{title: "x"}` from Ruby code) and reads a field of `nil` as null. A
  RailsHx view reads a field with a method call without it, and with the same
  index with it. See
  [Fields Of A Structure](profiles.md#fields-of-a-structure).
- `reflaxe_ruby_private_field_accessors`: declares the accessor of a private
  Haxe instance variable as `protected attr_accessor`, so Ruby code outside
  the class cannot read or write it. Without it every instance variable has a
  public accessor. See [Private Variables](#private-variables).
- `reflaxe_ruby_private_members`: everything that
  `reflaxe_ruby_private_field_accessors` does, and also declares private
  instance methods, the accessor methods of private properties, and the
  writer of a read-only public variable (`public var x(default, null)`) as
  `protected`. Without it these are public Ruby methods. In Rails jobs and
  cable connections it declares the accessors of private variables, and the
  writer of a read-only public variable, below the Ruby `private` line, as
  controllers, mailers, and channels do without a define. See
  [Private Methods](#private-methods).

See [Ruby Profiles](profiles.md) before choosing a non-default profile and
[Compiler Metadata](compiler-metadata.md) before using target metadata.

## Output Namespace

A pure Ruby build declares the Haxe types where Haxe puts them: a type
without a package is a top-level Ruby constant, and a package is a top-level
module. "Hello world" therefore defines `Main`, and also `Std`, `Sys`, `Type`,
`ValueType`, `StringBuf`, `IntIterator`, `Haxe`, `Ruby`, `HXRuby`, and one
empty module for each Haxe abstract (`Int`, `Bool`, `Float_`, `Dynamic`,
`Any`, `Null`, `Void`, `Class_`, `Enum`, `EnumValue`). That is harmless in a
program that owns its process. It is a problem for a library: the host
application gets all of those constants, a host that already defines `Sys` or
`Type` as something else fails to load, and Ruby 4.0 reserves `::Ruby`.

Two defines change that shape. Both are opt-in, and neither changes what the
program does.

```hxml
-D reflaxe_ruby_namespace_root=MyLib
-D reflaxe_ruby_prune_type_shells
```

With `reflaxe_ruby_namespace_root=MyLib`:

- Every generated declaration is nested in `module MyLib`. This includes
  your own types: `Main` is `MyLib::Main` and `app.Report` is
  `MyLib::App::Report`. A library gets one namespace, as a Ruby gem does.
  Ruby callers use those names.
- The `hxruby` runtime is nested too (`MyLib::HXRuby`, `MyLib::HxException`),
  so two libraries with different roots do not share one runtime copy.
- File names and directories do not change. `run.rb` calls `MyLib::Main.main`.
- The loader `hx_loader.rb` does not add the output directory to
  `$LOAD_PATH`. The generated files load each other with `require_relative`.
  A Ruby caller requires the loader by its path
  (`require_relative "vendor/my_lib/hx_loader"`), or adds the directory to
  the load path itself. Without the define, the loader puts the directory
  first on `$LOAD_PATH`, so a generated `std.rb` or `report.rb` answers
  `require "std"` or `require "report"` of the host. It puts the directory
  last when a generated file has the path of a Ruby library file, such as
  `net/http.rb` for a class `net.Http`.
- Require the loader, not one class file. A class file does not load the types
  that only its method bodies use, so a call can raise `uninitialized constant`.
- Haxe names do not change. `Type.getClassName` still answers `"app.Report"`,
  and `Type.resolveClass("app.Report")` finds `MyLib::App::Report`.
  Ruby's own reflection shows the Ruby name: `Module#name` answers
  `"MyLib::App::Report"`.
- An extern keeps its Ruby name. A reference such as `JSON` or
  `@:native("Faraday::Connection")` still finds the Ruby constant outside the
  root, because Ruby looks in the enclosing modules first and then at the top
  level.
- The value is a Ruby module name, or several joined with `::`
  (`MyCompany::MyLib`). The root must be a module in the host, not a class.
- On Ruby older than 3.2, `hxruby/data_define.rb` still adds `Data.define`
  to Ruby's own `Data`; that file is not nested.

With `reflaxe_ruby_prune_type_shells`, "hello world" writes 26 Ruby files
instead of 51. A shell is kept when the generated code names it, as in
`Std.isOfType(value, Int)`. What changes is what Ruby code can name: a
handwritten `Int` or `require "int"` fails when that shell was not written.
One Haxe lookup changes too, toward what the Haxe interpreter answers:
`Type.resolveEnum("Int")` returns the empty module in default output and
`null` when the shell was not written.

These shapes are opt-in for all of `1.x`, because Ruby code that calls the
generated classes names the top-level constants. The plan is to make both
the default in the next major release, with a define that restores the
top-level layout.

## Two Outputs In One Process

One Ruby process can load more than one compiled output: two libraries, a
library and a program, or a Rails app that also requires the `hxruby` gem.
Each output writes its own copy of the `hxruby` runtime (`hxruby/core.rb`,
and `hxruby/hx_exception.rb` when the program uses exceptions).

To ship a library that can meet another RubyHx output in one process, give
each library its own namespace root:

```hxml
# billing.hxml
-D reflaxe_ruby_namespace_root=Billing
# reports.hxml
-D reflaxe_ruby_namespace_root=Reports
```

```ruby
require_relative "vendor/billing/hx_loader"
require_relative "vendor/reports/hx_loader"
Billing::Invoice.new
```

Two outputs with different roots share nothing: each has its own runtime,
its own Haxe std classes and its own types, and neither changes
`$LOAD_PATH`. Outputs of different compiler versions load side by side, and
Ruby prints no warning, also with `-w`.

Without the define, both outputs declare the same top-level constants:

- The runtime loads once when the two copies have the same text. That is
  the case for two outputs of one compiler version, and for a Rails app and
  the `hxruby` gem of the same version. The second copy stops at its first
  statement, so Ruby does not define the methods again.
- When the text differs, because another compiler version wrote it, the
  second copy prints one warning that names both files, and then replaces
  the first, as earlier `1.x` releases did. Code compiled with one version
  then runs on the runtime of the other.

  ```text
  hxruby: this process loads two different hxruby runtimes:
    /app/vendor/billing/hxruby/core.rb
    /app/vendor/reports/hxruby/core.rb
  The second replaces the first, so code compiled with one runs on the other. Give each library
  its own -D reflaxe_ruby_namespace_root=<Module> (docs/getting-started.md, "Two Outputs In One Process").
  ```

- The Haxe std classes of the second output (`Std`, `Type`, `ValueType`,
  `Haxe::StackItem`) reopen those of the first. Ruby warns about each enum
  constructor that is set again (`already initialized constant
  ValueType::TNull`), and with `-w` about each method defined again. A std
  enum value made before the second output loaded is an instance of the
  replaced Ruby class, so `Type.enumEq` no longer finds it equal to the same
  value made after.
- Two of your own types with the same Haxe name are one Ruby class.
- Both loaders put their directory on `$LOAD_PATH`, normally first.

Two outputs with the same root are one namespace, as two outputs without a
root are. The runtime check above then works the same way, below the root.

## Reflection Metadata

Each class in pure Ruby output starts with two methods that only the
`hxruby` runtime reads:

```ruby
class Main
  def self.__hx_name()
    "Main"
  end
  def self.__hx_fields()
    {instance: [], static: ["main"]}
  end
  # ...
end
```

The runtime uses them to print the Haxe class name of an object that has no
`toString` (`Std.string`, `trace`, String `+`), for `Type` and `Reflect`,
for a field read of a `Dynamic` value or of a structure, and for
`haxe.Json.stringify`. Most programs never do that with an object.

`-D reflaxe_ruby_prune_reflection_metadata` leaves the two methods out of
every class when the compiler proves that no code that can run needs them.
It checks the whole program before it writes any file. Code that can run is
every function of your own types (Ruby code may call any of them), the
static initializers, and every library function that this code calls. The
metadata stays when that code:

- converts a value that can be an object to text. A `String`, number,
  `Bool`, function, or an array, enum or literal structure of those cannot
  be one; a value of a class type, an interface, a type parameter, a
  structure type or `Dynamic` can;
- throws such a value when it is not a `haxe.Exception`;
- calls `Type` or `Reflect` functions that read the metadata
  (`Type.getClassName`, `Reflect.field`) or that can create any object
  (`Type.createInstance`), or `haxe.Json.stringify`;
- calls `Type.resolveClass` or `Type.resolveEnum` in a program with a class
  whose Ruby constant is not spelled like its Haxe path: a private class, a
  name with an underscore (`Foo_Bar`), or a reserved name (`Queue_`);
- reads a field of a `Dynamic` value, or a field of a structure type whose
  fields an object of the program also has.

When the metadata stays, the output is the same as without the define. With
it left out, "hello world" is 154 lines shorter (788 instead of 942 lines,
without the runtime) and `examples/rubyhx_cli` is 279 lines shorter (1,666
instead of 1,945). Enums keep their metadata.

Like the shapes above, this is opt-in for `1.x`: Ruby code that asks a
generated class for `__hx_name` or `__hx_fields`, or that calls the runtime
reflection (`HXRuby.stringify`, `Std.string`) on a generated object, gets a
different answer when the methods are not written. Rails output always keeps
the metadata.

## Private Variables

By default the compiler declares every instance variable with a public
`attr_accessor`, also a private one, except in the Rails artifacts below.
Ruby code can then read and write state that the Haxe class keeps private: the
Ruby `StringBuf` exposes its `buffer`.
`-D reflaxe_ruby_private_field_accessors` declares the accessor of a private
instance variable `protected`:

```ruby
class StringBuf
  protected attr_accessor :buffer
  # ...
end
```

Haxe `private` and Ruby `protected` follow almost the same rule. The class
and its subclasses can use the variable on any instance of the class, as in
`other.balance` inside a `compare(other)` method, so that code does not
change. Ruby code outside the class gets a `NoMethodError` ("protected method
called").

Haxe also allows some accesses that Ruby `protected` refuses: a static method
of the class, a class named by `@:access` or `@:allow`, code inside
`@:privateAccess`, and an `inline` method that Haxe expands in another class.
The compiler writes these accesses as `account.__send__(:balance)` and
`account.__send__(:balance=, value)`, which ignore Ruby visibility.

What does not change:

- Static variables keep a public accessor. An instance method reads a private
  static through the class (`Account.serial`), and no Ruby visibility allows
  that call but refuses it from other code.
- Rails models, controllers, mailers, jobs, channels, and cable connections
  do not follow the define. A model declares no accessor for its attributes.
  Controllers, mailers, and channels declare the accessor of a private
  variable below the Ruby `private` line without a define, because Rails runs
  their public methods by name (`haxe_ruby-fj0j.43`; see the
  [controller guide](railshx-controller-guide.md#instance-variables)). Jobs
  and cable connections keep public accessors; `-D reflaxe_ruby_private_members`
  declares theirs below `private` too. The define applies to the other classes
  of a Rails build, such as the compiled std types.
- `Reflect.field`, `Reflect.setField`, `Reflect.fields`, and `Dynamic` access
  work as before. One answer changes: `Reflect.hasField` returns false for a
  private variable that was never assigned. Haxe guarantees `hasField` only
  for anonymous structures.
- Private methods, and the accessor methods of a private property, stay
  public Ruby methods. `-D reflaxe_ruby_private_members` changes that too;
  see [Private Methods](#private-methods).

This shape is opt-in for all of `1.x`, because Ruby code can call the public
accessors today. The plan is to make it the default in the next major
release.

## Private Methods

`-D reflaxe_ruby_private_members` applies the rule of the previous section to
everything a Haxe class keeps private. It includes
`reflaxe_ruby_private_field_accessors`, which stays a separate define because
it shipped first and its output does not change.

```haxe
class Counter {
	public var count(default, null):Int = 0;
	@:isVar public var limit(get, set):Int = 10;

	function bump(by:Int):Int
		return count += by;

	function get_limit():Int
		return limit;

	function set_limit(value:Int):Int
		return limit = value < 0 ? 0 : value;
}
```

```ruby
class Counter
  attr_reader :count
  protected attr_writer :count
  protected attr_accessor :limit
  def bump(by)
    # ...
  end
  protected :bump
  def get_limit()
    # ...
  end
  # ...
end
```

- A private instance method is `protected`. Calls on `self` and on another
  instance of the class or a subclass do not change.
- A public variable that only the class may write (`(default, null)`,
  `(default, never)`, or `final`) gets a public `attr_reader` and a protected
  `attr_writer`. The storage of a `get`/`set` property is protected, so Ruby
  code cannot skip the accessor.
- The accessor methods of a private property are protected. The accessor
  methods of a public property stay public, because Haxe calls them for
  every read or write of that property, also from outside the class:
  `counter.limit = 5` is `counter.set_limit(5)`.
- The same accesses as for variables use `__send__`: a static method of the
  class, `@:access`, `@:allow`, `@:privateAccess`, and an expanded `inline`
  method, for example `counter.__send__(:bump, 1)`. A call on another
  instance also uses `__send__` when a subclass overrides the method with a
  private method: Ruby checks the caller against the class of the method it
  finds, so the base class could not call the override.
- `Reflect.field`, `Reflect.callMethod`, `Reflect.getProperty`,
  `Reflect.setProperty`, and calls through `Dynamic` find protected methods.

What stays public:

- Static methods, for the reason given for static variables.
- Constructors, `dynamic` methods, and the members of Rails models,
  controllers, mailers, jobs, channels, and cable connections, which follow
  their own rule (see [Private Variables](#private-variables)). The one
  change there: the define declares the accessors of private variables of
  jobs and cable connections below the Ruby `private` line.
- `toString` and `iterator`, which the runtime calls for `Std.string` and
  `for` loops, and methods with a Ruby keyword or block signature
  (`@:rubyKwargs`, `@:rubyBlockArg`), which exist for Ruby callers.

Ruby code, and any Ruby library, can no longer call a private Haxe method.
Make a method `public` when Ruby code calls it by name. Like the previous
section, this shape is opt-in for all of `1.x` and planned as the default of
the next major release.

## Try Ruby Interop

The callable example proves Haxe-owned APIs can expose ordinary Ruby blocks,
keywords, forwarding, and method values to handwritten Ruby callers:

```bash
npm run test:ruby-callable-abi-example
```

Continue with:

- [`examples/ruby_callable_abi`](../examples/ruby_callable_abi)
- [Ruby Callable And Method ABI](ruby-callable-abi.md)
- [Ruby Extension Interop](ruby-extension-interop.md)
- [Ruby Stdlib Facades](ruby-stdlib-facades.md)

## Try RailsHx

To use RailsHx as a Haxe-first authoring path, prepare and run the canonical
generated Rails app:

```bash
rake todoapp:start
```

For the integrated edit loop:

```bash
rake todoapp:dev
```

The reference app demonstrates a workflow where nearly all owned application
source is Haxe/HHX: models, controllers, migrations,
routes, HHX views, Devise-backed auth, Turbo/ActionCable, Haxe-authored browser
code, Rails tests, Playwright, and a production build. See the
[RailsHx Skeleton And Todoapp Tutorial](railshx-skeleton-and-todoapp-tutorial.md).

Two focused guides explain the less familiar authoring layers:

- [Typed Views And HHX](railshx-typed-views.md) shows how TSX-like HHX catches
  markup, expression, locals, helper, route, field, and component mistakes
  before emitting normal Rails ERB.
- [Client JavaScript And Genes](railshx-client-javascript.md) explains why the
  canonical browser build uses the Genes custom ES-module generator rather than
  Reflaxe.Ruby or Haxe's stock JavaScript emitter.

To prove gradual adoption instead:

```bash
npm run test:rails-interop
```

That example keeps existing Ruby/ERB source authoritative while typed Haxe
consumes it and Ruby callers consume generated Haxe artifacts. See
[RailsHx Gradual Adoption](railshx-gradual-adoption.md).

## Generate Or Adopt An App

Rails-facing commands are normal Rails generators and Rake tasks. Common
entrypoints are:

```bash
bin/rails generate hxruby:install MyApp
bin/rails generate hxruby:scaffold Todo 'title:string!' done:boolean
bin/rails generate hxruby:adopt --service LegacyPriceFormatter
bin/railshx-dev # or: bundle exec rake hxruby:dev
bundle exec rake hxruby:doctor
bundle exec rake hxruby:check
RAILS_ENV=production bundle exec rake hxruby:production
```

### Your First Pages

These commands give pages that list, show, create, edit, and delete trips:

```bash
bin/rails generate hxruby:scaffold City 'name:string!'
bin/rails generate hxruby:scaffold Trip 'title:string!' 'seats:integer!' 'city:references!'
bundle exec rake hxruby:compile
bin/rails db:migrate
bin/rails server
```

Open `/trips/new`. The scaffold has the seven actions of `rails generate
scaffold`. This is the create action, and the fields that it accepts:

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

<!-- scaffold: src_haxe/controllers/TripsController.hx -->
```haxe
	function tripParams() {
		return permit(Trip, [title, seats, cityId]);
	}
```

A trip that is not valid shows the form again, with the values and the messages.
The pages for a new trip and for a change share one form:

<!-- scaffold: src_haxe/views/trips/FormView.hx -->
```haxe
package views.trips;

import models.City;
import models.Trip;
import rails.action_view.HtmlNode;
import routes.Routes;

@:railsTemplate("controllers/trips/_form")
class FormView {
	public static function render(trip:Trip, cities:Array<City>):HtmlNode {
		return <form_with model=${trip} url=${trip.persisted() ? Routes.tripPath(trip.id) : Routes.tripsPath()}>
			<div>
				<field_label name=${Trip.f.title} style="display: block">Title</field_label>
				<text_field name=${Trip.f.title} />
				<field_errors name=${Trip.f.title} style="color: red" />
			</div>
			<div>
				<field_label name=${Trip.f.seats} style="display: block">Seats</field_label>
				<number_field name=${Trip.f.seats} />
				<field_errors name=${Trip.f.seats} style="color: red" />
			</div>
			<div>
				<field_label name=${Trip.f.cityId} style="display: block">City</field_label>
				<select name=${Trip.f.cityId} options=${cities} value=${City.f.id} label=${City.f.name} prompt="Choose a city" />
				<field_errors name=${Trip.a.city} style="color: red" />
			</div>
			<submit>Save trip</submit>
		</form_with>;
	}
}
```

The compiler knows the columns, the routes, and the values that each view takes.
Rename a column of `Trip`, and the compile names each input, permit list, and
test that still has the old name.

`bin/rails test` runs the generated tests. More about the scaffold is in
[RailsHx Generator Workflows](railshx-generator-workflows.md#scaffold).

To add RailsHx to an application that already exists, follow
[Add RailsHx To An Existing Rails App](add-railshx-to-an-existing-app.md). It
goes from the release files to the first typed controller and view, one step
at a time. The complete command and ownership contract lives in
[RailsHx Generator Workflows](railshx-generator-workflows.md).

For failures, use Haxe/HHX locations from compile diagnostics and from the
server backtraces, which name the generated line and the Haxe line.
[Debugging Generated Applications](debugging.md) shows both and lists the limits.
If a coding agent writes the code, give it
[Working With Coding Agents](agent-workflow.md).

## Set Up Your Editor

Completion, types under the cursor, "go to definition", and "find usages" come
from the Haxe compiler. In Visual Studio Code, install the extension
`nadako.vshaxe`.

A Rails app has two builds: `build.hxml` for the server code, and
`build-client.hxml` for the browser code. The extension uses one build at a
time. It must know which files belong to which build, and where the `hxruby` gem
is, because the browser build reads files from the gem. Rake sets that path for
its own compiles only.

1. Find the directory of the gem:

   ```bash
   bundle show hxruby
   ```

2. Write `.vscode/settings.json`. Put the directory in `HXRUBY_GEM_ROOT`:

   ```json
   {
     "haxe.executable": {
       "path": "haxe",
       "env": { "HXRUBY_GEM_ROOT": "/path/to/the/hxruby/gem" }
     },
     "haxe.configurations": [
       {
         "label": "Browser code",
         "args": ["build-client.hxml"],
         "files": ["src_haxe/client/**/*.hx"]
       },
       {
         "label": "Server code",
         "args": ["build.hxml"],
         "files": ["src_haxe/**/*.hx"]
       }
     ]
   }
   ```

   Keep the browser entry first. The extension uses the first entry that matches
   the open file. It starts the Haxe server again when the entry changes, so the
   first answer after that takes some seconds.

   `build-client.hxml` finds two libraries through `haxe_libraries/`, which only
   the lix `haxe` command reads. With plain Haxe, write these `args` in the
   browser entry, with the directory of the gem two times:

   ```json
   ["-cp", "src_haxe",
    "-cp", "/path/to/the/hxruby/gem/std",
    "-cp", "/path/to/the/hxruby/gem/vendor/genes/src",
    "-D", "js-es=6",
    "--macro", "rails.macros.HotwireContractMacro.enable()",
    "-main", "client.Boot",
    "-js", "app/javascript/railshx/app.js"]
   ```

3. Do not commit the file when your team installs the gem in different
   directories.

When you open the project, the extension runs one compile of the active build to
fill its cache. That compile uses `--no-output`, so it changes no file. You can
use the same option to check the code without writing Ruby, for example in CI:

```bash
haxe build.hxml --no-output
```

It reports each error and warning of an ordinary compile, and it fails when an
ordinary compile fails.

In a view, completion also works between the attributes of a tag. For
`<link_to |>` it lists `url`, `text`, and the attributes of a link, and for
`<partial |/>` only `template` and `locals`. The list is a help and not a rule:
an HTML tag accepts other names too, such as your own `data-` attributes.

Other editors need the same two things: the `.hxml` file of the build, and
`HXRUBY_GEM_ROOT` in the environment.

If a syntax error is in another file that your file needs, Haxe gives no
completion until you correct it. Most other errors stay in their own file.

## Where To Go Next

- [Why RubyHx](why-rubyhx.md) for the product model and tradeoffs.
- [Working With Coding Agents](agent-workflow.md) for the edit-check-fix loop.
- [Docs Index](README.md) for all RubyHx/RailsHx guides.
- [Production Readiness](railshx-production-readiness.md) for supported scope
  and mandatory gates.
- [Packages And Installation](packages-and-installation.md) for release ZIP/gem
  consumption.
- [Repository Development](development.md) for contributor checks and layout.
