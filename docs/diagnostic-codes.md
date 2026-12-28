# Machine-Readable Diagnostics And Codes

The `hxruby:*` Rake tasks can print their result as one JSON document, and a
first set of RailsHx diagnostics has stable codes. Coding agents and editors
use both, so that they do not parse message text.

For the work loop of an agent, read
[Working With Coding Agents](agent-workflow.md).

## `FORMAT=json`

These tasks accept `FORMAT=json`:

| Task | The document reports |
| --- | --- |
| `hxruby:check` | The compile, the `ruby -c` check of the generated Ruby, and the manifest check |
| `hxruby:compile` | The server compile |
| `hxruby:compile:client` | The client compile |
| `hxruby:doctor` | Each `INFO`, `WARN` and `ERROR` line |

```bash
bundle exec rake hxruby:check FORMAT=json 2>/dev/null
```

With `FORMAT=json`:

- Standard output has exactly one line, and that line is the JSON document.
  This is true for a passing task and for a failed task.
- The text that the task prints without `FORMAT=json` goes to the error
  stream. This includes the compiler output and the `[hxruby] hint:` lines.
- The process status is `0` when `ok` is `true`, and `1` when it is `false`.
  The Rake trace (`rake aborted!`) is not printed.
- `FORMAT=text`, or no `FORMAT`, gives the usual text. Any other value stops
  the task.

## The Document

The checked JSON Schema is
[`hxruby-diagnostics.schema.json`](hxruby-diagnostics.schema.json).
`schemaVersion` is `1`. It changes only when a reader of version 1 would read
a document wrongly. A new optional value, such as a new code or a new task
name, does not change it.

| Key | Value |
| --- | --- |
| `schemaVersion` | `1` |
| `tool` | `"hxruby"` |
| `task` | The Rake task, for example `"hxruby:check"` |
| `ok` | `true` when the task passed |
| `diagnostics` | An array, in the order the task found them. A failed task has at least one diagnostic with the severity `error`. |

Each diagnostic has all of these keys. A value that is not known is `null`.

| Key | Value |
| --- | --- |
| `severity` | `"error"`, `"warning"` or `"info"` |
| `source` | `"haxe"` when the Haxe compiler wrote the message (this includes RailsHx macros and the RailsHx compiler); `"hxruby"` when a Rake task wrote it |
| `code` | A code from the table below, or `null` when the diagnostic has no code yet |
| `file` | The path as the tool printed it: relative to the directory of the task, or absolute. For `source` `haxe` it is Haxe or HHX source, never generated Ruby. |
| `line` | The first line, from 1 |
| `column` | The first column on `line`, from 1. `null` when the compiler gave only a line range. |
| `endLine` | The last line, from 1 |
| `endColumn` | The column after the last character on `endLine`, from 1 |
| `message` | The message, without the code tag. The following lines of one compiler message are joined with a line feed. |
| `hint` | The Rails-level next step for a plain Haxe type error, or `null`. It is the text of the `[hxruby] hint:` line without the file and line. See [What the hints mean](agent-workflow.md#what-the-hints-mean). |

This is the document for a build with a missing route helper. It is printed
on one line; it is formatted here.

<!-- error: view-route-missing -->
```json
{
  "schemaVersion": 1,
  "tool": "hxruby",
  "task": "hxruby:check",
  "ok": false,
  "diagnostics": [
    {
      "severity": "error",
      "source": "haxe",
      "code": "RHX3001",
      "file": "src_haxe/views/TodoListView.hx",
      "line": 23,
      "column": 21,
      "endLine": 23,
      "endColumn": 32,
      "message": "Class<routes.Routes> has no field missingPath",
      "hint": "`missingPath` is not a route helper. For a new route, add the route and run `bundle exec rake hxruby:gen:routes` to refresh the route externs. For a wrong name, use a helper that the route extern declares."
    }
  ]
}
```

### How the compiler text is read

Haxe 4.3 has no structured error output, so the tasks parse the compiler
text. The parser reads the default report format, `-D message.reporting=indent`
and `-D message.reporting=pretty`, and reads the same fields from each.

- `characters 36-47` becomes `column` 36 and `endColumn` 47. `lines 9-11`
  becomes `line` 9 and `endLine` 11 with no columns.
- The following lines of one message (`... For function argument 'locals'`)
  belong to the diagnostic before them.
- Haxe prints the reasons for a failed overload as many separate errors. When a
  hint knows the cause, as for a wrong column name in `where`, the document has
  one diagnostic for the report. It has the position of the cause, and its
  `message` starts with the cause. The other lines of the report follow in the
  same `message`. When no hint knows the cause, each error is a diagnostic. Read
  them in order.
- A failed build always gives at least one error. When the parser finds no
  error in the text, the whole text is the `message` of one error without a
  file. A missing main class is an example.
- A line of the default format that has no position and no code tag is not a
  diagnostic, because a build can print other text on its error stream.

## Codes

A code is `RHX` and four digits. The first digit is the origin:

| Range | Origin | How the code reaches you |
| --- | --- | --- |
| `RHX1xxx` | The `hxruby` Rake tasks and generators | In `code` of the JSON document. The text of these messages does not show the code. |
| `RHX2xxx` | The RailsHx compiler and macros | The message starts with the code as a tag: `[RHX2008] Template.of/layout expects ...`<!-- error: template-of-plain-class -->. The tag is in every output, also from a direct `haxe build.hxml` run. The JSON document has the code in `code` and the message without the tag. |
| `RHX3xxx` | A plain Haxe type error that has a known RailsHx meaning | In `code` of the JSON document, with the hint in `hint`. The compiler text is not changed. |

Rules:

- A code never changes its meaning, and a retired code is never used again.
- The message text can change. Match on the code, not on the text.
- One table holds the codes:
  [`lib/hxruby/diagnostic_codes.json`](../lib/hxruby/diagnostic_codes.json).
  The Rake tasks read it. The Haxe constants in
  `std/rails/macros/RailsDiagnosticCodes.hx` and the table below are
  generated from it with `node scripts/ci/diagnostic-codes-check.js --write`.
  `npm run test:diagnostic-codes` fails when a code is repeated, is not in
  use, or is not in this document.
- To add a code, add an entry to the JSON file, run the command above, and
  use the new constant (Haxe) or name (Ruby) at the message. Then add an
  example: a case in
  [`test/docs_diagnostics/cases.json`](../test/docs_diagnostics/cases.json).

[Diagnostic Examples](diagnostic-examples.md) shows a mistake, the message, and
the correct code for each code that one compile can show.

<!-- diagnostic-codes:start (generated by scripts/ci/diagnostic-codes-check.js --write) -->

| Code | Name | Origin | Meaning |
| --- | --- | --- | --- |
| `RHX1001` | `compiled-output-edited` | Rake task or generator | A compiled file was edited by hand. The manifest checksum no longer matches. Move the change into the Haxe source and run hxruby:compile. |
| `RHX1002` | `generated-file-edited` | Rake task or generator | A generator-owned file was edited by hand. Run its generator again with --force, or remove its manifest entry and generated header to keep the edit. |
| `RHX1003` | `manifest-output-missing` | Rake task or generator | The manifest lists a generated file that is not on disk. Run hxruby:compile or hxruby:clean. |
| `RHX1004` | `manifest-invalid` | Rake task or generator | The generated-file manifest is not valid: bad JSON, an unsupported version, or an entry with an unsafe path or a bad checksum. |
| `RHX1010` | `unowned-file-refused` | Rake task or generator | A generator or Rake task refused to overwrite a file that RailsHx does not own. Keep the file, or run again with --force (FORCE=1 for a Rake task) to take ownership. |
| `RHX1011` | `modified-output-refused` | Rake task or generator | A generator or hxruby:clean refused to replace or remove a RailsHx output that was edited by hand. |
| `RHX1012` | `unowned-migration-refused` | Rake task or generator | The migration generator refused to replace a migration file that RailsHx does not own. |
| `RHX1020` | `haxe-library-missing` | Rake task or generator | The build names a Haxe library that the toolchain cannot find. The message gives the install command. |
| `RHX1021` | `lix-shim-failed` | Rake task or generator | The lix haxe command stopped with status 244 before the compiler started. Check .haxerc and haxe_libraries/, then run lix download. |
| `RHX1022` | `haxe-not-on-path` | Rake task or generator | The haxe command is not on the PATH. |
| `RHX1023` | `build-file-missing` | Rake task or generator | The server Haxe build file (build.hxml or HXRUBY_HXML) is missing. |
| `RHX1030` | `generated-ruby-syntax-error` | Rake task or generator | ruby -c rejected a generated Ruby file. This is a compiler defect or an unchecked raw Ruby escape; fix the Haxe owner, not the generated file. |
| `RHX2001` | `requires-rails-mode` | Compiler or macro | Rails artifact metadata such as @:railsRoutes needs -D reflaxe_ruby_rails in the build file. |
| `RHX2002` | `template-path-missing` | Compiler or macro | @:railsTemplate needs a Rails template path string. |
| `RHX2003` | `form-field-outside-form` | Compiler or macro | A form field tag is used outside <form_with> or H.formWith(...). |
| `RHX2004` | `migration-sql-not-literal` | Compiler or macro | A migration ExecuteSql or DataMigration operation needs non-empty literal up and rollback SQL strings. |
| `RHX2005` | `routes-block-empty` | Compiler or macro | A @:railsRoutes routes block declares no route. |
| `RHX2006` | `test-owner-not-annotated` | Compiler or macro | @:railsChannelTest or @:railsConnectionTest names a class that does not carry the required Rails metadata. |
| `RHX2007` | `not-a-view-class` | Compiler or macro | Template.of, Template.layout or Component.of got something that is not a RailsHx view class reference. |
| `RHX2008` | `view-class-without-template` | Compiler or macro | The view class passed to Template.of, Template.layout or Component.of has no @:railsTemplate metadata. |
| `RHX2009` | `template-locals-mismatch` | Compiler or macro | The locals of a render do not match the Template<TLocals> or Component<TLocals> contract of the view. The message names the missing and the undeclared locals. For a Component.of call it is an error only when the view always reads a missing local, and otherwise a warning; -D reflaxe_ruby_strict_component_locals makes it an error. For a ViewMacro render or a MailerMacro mail, an undeclared local is a warning; -D reflaxe_ruby_strict_undeclared_locals makes it an error. |
| `RHX2010` | `controller-method-missing` | Compiler or macro | A controller lifecycle declaration names a method that the controller does not declare. |
| `RHX2011` | `controller-action-missing` | Compiler or macro | A controller lifecycle declaration or a route names an action that the controller does not declare. |
| `RHX2012` | `job-queue-name-empty` | Compiler or macro | queueAs needs a non-empty queue name. |
| `RHX2013` | `migration-table-unknown` | Compiler or macro | A migration without models or knownModels names a table that no @:railsModel class, Haxe migration, or externalTables entry declares, one edit away from a known table. A warning; -D reflaxe_ruby_strict_migration_tables makes it an error. |
| `RHX2014` | `migration-sqlite-cascade-rebuild` | Compiler or macro | A migration operation makes Rails rebuild a table on SQLite while an ON DELETE CASCADE or SET NULL foreign key points at it; inside the migration transaction the rebuild deletes or nullifies the child rows. A warning; -D reflaxe_ruby_strict_sqlite_cascade_rebuilds makes it an error. |
| `RHX2015` | `view-root-outside-project` | Compiler or macro | Template.existing, Component.existing, or StreamTarget.existing found its Rails ERB file only outside the project: in an app/views directory that is not between the source file and the compiler working directory, in that directory, or in the ruby_output Rails app. Earlier releases searched every parent directory. A warning; -D reflaxe_ruby_strict_view_roots makes it an error. |
| `RHX2016` | `model-column-type-unresolved` | Compiler or macro | A model column has no precise type for its field ref and criteria, so it accepts any value there: a @:railsColumn declared without a type whose initializer is not a literal, or a column of an associated model that is read from its source file, because that model is still being built, and names a type the file neither imports nor writes with its full path. A warning; -D reflaxe_ruby_strict_model_column_types makes it an error. |
| `RHX2017` | `model-criteria-undeclared` | Compiler or macro | A @:railsModel declares no @:railsColumn, so its query criteria (where, whereNot, rewhere, findBy, exists) accept any field and a misspelled column fails only when Rails runs the query. A warning at the model; -D reflaxe_ruby_strict_model_criteria types the criteria as UndeclaredCriteria, which accepts no object, so a criteria call on such a model is a compile error. |
| `RHX2020` | `output-ownership-refused` | Compiler or macro | The compiler refused to overwrite a Rails file that RailsHx does not own. Keep it Rails-owned, or compile once with the force define to take ownership. For a Rails-owned db/migrate file the force define is deprecated: it still replaces the file but reports this code as a warning, and -D reflaxe_ruby_strict_migration_ownership makes it an error. Move such a migration through a reviewed hxruby:adopt transfer. |
| `RHX2021` | `output-ownership-check-failed` | Compiler or macro | The compile stopped before any write, because of one or more RHX2020, RHX2025, or RHX2038 refusals, or because a migration ownership transfer is unfinished (run hxruby:adopt --migrations --recover). |
| `RHX2022` | `mailer-action-named-new` | Compiler or macro | A mailer action has the Ruby name new (@:native("new")). Rails sends mail through a call on the mailer class, and Mailer.new(...) creates a mailer object instead of running the action. Rename the action; templateName: "new" keeps the template name. |
| `RHX2023` | `model-scope-name-reserved` | Compiler or macro | A @:railsScope has a name that Active Record reserves for a class method (new, allocate, name, superclass, private, public, protected). Rails' scope raises ArgumentError for it when the model loads. Rename the scope. |
| `RHX2024` | `controller-action-not-public` | Compiler or macro | A route or a controller lifecycle only/except list names a controller method that is private in Haxe. Rails runs only public instance methods as actions, and RailsHx emits a private Haxe method as a private Ruby method, so the route finds no action and the filter option never matches. Make the method public, or name the public action that calls it. |
| `RHX2025` | `transferred-migration-drift` | Compiler or macro | A compile would change or delete a db/migrate file that a reviewed hxruby:adopt transfer moved to RailsHx: its generated Ruby or the file no longer has the SHA-256 that .railshx/manifest.json records, or the build no longer compiles its Haxe class. Databases may already have run the migration, so the compile stops before any write. Restore the recorded bytes or the import, and put a schema change in a new migration. To write new generated bytes, first run hxruby:adopt --migrations --review-rewrite, which compares their operations with the recorded ones and prints the define only when they match, then compile once with -D railshx_rewrite_transferred_migration=<sha256>. The same code warns when that define rewrites a migration or lists a digest that no migration needs. |
| `RHX2026` | `test-class-variable` | Compiler or macro | A Haxe-authored Rails test uses a variable of its class that has an initial value or a name that Rails uses for its own state in a test, or a dynamic function. Rails makes a new test object for each test, so nothing would run the initial value. Set the variable in a setup block, or use a static inline final constant or a function. |
| `RHX2027` | `test-helper-of-other-class` | Compiler or macro | A Haxe-authored Rails test uses a helper of another @:railsTest class. Each helper is a private method of its own test class: declare it in the test class that calls it. |
| `RHX2028` | `model-constructor-body` | Compiler or macro | A @:railsModel constructor has code besides a super call with its own arguments. Active Record does not run it for loaded rows: use @:railsCallback("after_initialize") or a column default. |
| `RHX2029` | `artifact-constructor-body` | Compiler or macro | A controller, mailer, job, channel, or ActionCable connection has constructor code besides a super call with its own arguments, or an instance variable with an initial value. Rails creates these objects itself and RailsHx emits no constructor, so the code never runs: use a before_action callback (controller or mailer: a beforeAction in static final lifecycle), perform arguments (job), subscribed (channel), or connect (connection). |
| `RHX2030` | `test-helper-name-conflict` | Compiler or macro | A Haxe-authored Rails test reaches two functions of its @:railsTest class and its Haxe base classes that would be private methods with the same Ruby name, or calls a base class function through super. The generated test class has one method for each name and does not extend the Haxe base classes: rename one function, and call base functions without super. |
| `RHX2031` | `mailer-lifecycle-reference` | Compiler or macro | A callback, rescueFrom, or computed default in the lifecycle of a @:railsMailer names no private instance method of the mailer with the shape Rails calls (no arguments; aroundAction and aroundDeliver: one Void->Void block argument and @:rubyBlockArg; rescueFrom: no argument, or the exception), or an only/except list names no public mail action, or a delivery callback has options, which Rails ignores. Declare the method on the mailer, or correct the declaration. |
| `RHX2032` | `mailer-default-invalid` | Compiler or macro | A defaults declaration in the lifecycle of a @:railsMailer uses a key that is not a typed ActionMailer header option (MailDefaults), sets a header twice, or has a value that is not known at compile time. Use a MailDefaults key. For a value that changes per message, name a private method that returns it. |
| `RHX2033` | `artifact-variable-public-writer` | Compiler or macro | A warning: an instance variable of a controller, mailer, or ActionCable channel is public and has a public writer. Rails runs each public method of these classes by name, so the writer (name=) is an action: a route, a call on the mailer class, or a client perform of a channel can replace the value. Declare the variable without public, or with (default, null), and its accessor is a private Ruby method. -D reflaxe_ruby_strict_public_artifact_variables makes it an error. |
| `RHX2034` | `object-literal-local-field` | Compiler or macro | A render passes an object literal as a local, and the view reads a field of that local on every render. In Rails the literal is a Ruby Hash with String keys, and the view reads the field with a method call (user.name), so the render fails. Pass each field as its own local, or pass an object of a class that declares the fields. |
| `RHX2035` | `view-helper-recursion` | Compiler or macro | A static helper of a @:railsTemplate class calls itself, directly or through another helper. The compiler writes the body of a helper into the template, so it cannot inline one that has no end. |
| `RHX2036` | `migration-date-default-invalid` | Compiler or macro | A migration gives a date, datetime, or time column a default that is not a date or time value, such as CURRENT_TIMESTAMP; Rails would drop the default without an error. For ChangeDefault it is a warning in major 1, an error with -D reflaxe_ruby_strict_migration_defaults. |
| `RHX2037` | `view-state-change` | Compiler or macro | An expression in a view changes a value with ++, --, or an assignment, so a later read in the view shows another value. A warning in major 1, an error with -D reflaxe_ruby_strict_view_state. |
| `RHX2038` | `plain-output-ownership` | Compiler or macro | A compile without Rails mode found a file at an emitted path that has no sign of the compiler. When the file is certainly not compiler output, the compile stops before any write; when that is uncertain, the file is replaced and this code is a warning, and -D reflaxe_ruby_strict_output_ownership makes it an error. Move or rename the file, or compile once with -D railshx_force_output_ownership to replace it. |
| `RHX2039` | `output-path-collision` | Compiler or macro | Two parts of one build write the same file: a Haxe type and a file that the compiler writes itself (the loader, run.rb, the hxruby runtime, a Rails initializer), or two Rails artifacts such as two templates with one path. One of them would be lost. Rename the type or change one path. |
| `RHX2040` | `replaced-stale-output-kept` | Compiler or macro | A warning: the output of a Haxe type that is no longer in the build was replaced by a file without a generated header. The compiler keeps the file instead of deleting it as stale output, and it belongs to the application from now on. Delete it if it is not needed. |
| `RHX2041` | `url-host-open` | Compiler or macro | A URL in a view leaves its host open: a String follows a literal that does not end the host, a route helper that returns / meets a literal that starts with /, a String fills a glob at the start of a route path, SafeUrl.checked selects the page in a frame, a SafeUrl of unknown source selects other page content, a meta refresh takes its target from a String, or an SVG animation that can write href takes a String. A warning in major 1, an error with -D reflaxe_ruby_strict_url_origins. |
| `RHX2042` | `migration-default-mismatch` | Compiler or macro | A migration default does not fit its column: StringDefault with the text of a JSON object on a JSON column, JsonDefault or SqlDefault on a column of another type, or JsonDefault without JSON text. For a column that ChangeDefault changes, it is a warning in major 1, an error with -D reflaxe_ruby_strict_migration_defaults. |
| `RHX2043` | `form-model-scope` | Compiler or macro | A record-bound <form_with model=...> has no usable params scope: its scope is the param key of another model, or it has no scope and the type of its record is not a RailsHx model. |
| `RHX2044` | `attribute-name-not-constant` | Compiler or macro | The attribute name of an HHX tag is a splice, as in <div ${TodoHooks.flashAttr}>, and it is not a String constant of a class, or its text is not an attribute name. Use a static inline final with a literal value. |
| `RHX2045` | `model-association-mismatch` | Compiler or macro | An association of a @:railsModel compiles but does not do what it says: inverseOf leads to another model, a through association has no source association that RailsHx can find, or touch: true updates a model without timestamps. A warning; -D reflaxe_ruby_strict_associations makes it an error. |
| `RHX2046` | `rails-owned-model-class-macro` | Compiler or macro | A Rails-owned (extern) @:railsModel carries @:railsClassMacro or @:devise. RailsHx emits no Ruby for the model, so the class macro has an effect only if the Ruby model file has it. A warning; -D reflaxe_ruby_strict_rails_owned_models makes it an error. |
| `RHX2047` | `migration-key-mismatch` | Compiler or macro | A migration operation leaves the column or the table of a foreign key to Rails, or names a key column by the association, and the known model uses another column or table. A warning; -D reflaxe_ruby_strict_migration_keys makes it an error. |
| `RHX2048` | `strict-types-escape` | Compiler or macro | Application code leaves the type system (Dynamic, Any, an unchecked cast, untyped, Reflect access by name, or js.Syntax.code), or allows such a place without a reason. Reported only with -D reflaxe_ruby_strict_types. |
| `RHX2049` | `query-join-missing` | Compiler or macro | An ActiveRecord query filters or sorts by a column of an association that it does not join. The database would report an unknown column each time the query runs. |
| `RHX2050` | `model-table-name-default` | Compiler or macro | A @:railsModel without a table name gets a default name that is not the one of Rails, such as categorys for Category. A warning; -D reflaxe_ruby_strict_model_table_names makes it an error. |
| `RHX2051` | `model-date-column` | Compiler or macro | A @:railsColumn has the type Date of the Haxe standard library, and Rails returns a ruby.Date or a TimeWithZone. A warning; -D reflaxe_ruby_strict_date_columns makes it an error. |
| `RHX2052` | `route-resource-name` | Compiler or macro | resource(Model) gets a route name that is not the singular of Rails, such as people for Person. A warning; -D reflaxe_ruby_strict_resource_names makes it an error. |
| `RHX2053` | `test-member-type` | Compiler or macro | The value of includes or notIncludes has a type that no element of the collection has. -D reflaxe_ruby_strict_test_values makes the warning an error. |
| `RHX2054` | `model-column-database-type` | Compiler or macro | A migration creates a table from a model, and a column has a Haxe type without a column type in the database. Write dbType. |
| `RHX2055` | `model-column-migration` | Compiler or macro | The column that a migration creates from a model does not fit the Haxe field: its type, NULL, the default value, or the digits. -D reflaxe_ruby_strict_model_columns makes the warning an error. |
| `RHX2056` | `model-nested-attributes` | Compiler or macro | A permit list, a form or test params name nested attributes that the model does not accept. -D reflaxe_ruby_strict_nested_attributes makes the warning an error. |
| `RHX2057` | `form-field-model` | Compiler or macro | An input in <form_with> names a nullable column of another model than the form, so Rails posts it as an attribute that the model of the form does not have. -D reflaxe_ruby_strict_form_fields makes the warning an error. |
| `RHX2058` | `params-json-rows` | Compiler or macro | Nested params permit a JSON column that holds an array of objects, and its Haxe type does not give the keys of the objects. Rails drops the array. -D reflaxe_ruby_strict_nested_json makes the warning an error. |
| `RHX2059` | `text-misused` | Compiler or macro | A text of a locale file is not called, a level of the file is used as a value, or the values of a text are not an object literal. |
| `RHX2060` | `migration-unique-without-index` | Compiler or macro | A model column has unique: true without index: true, a migration creates the table with models, and no migration adds a unique index. The database accepts two rows with the same value. A warning; -D reflaxe_ruby_strict_migration_models makes it an error. |
| `RHX2061` | `migration-model-column-missing` | Compiler or macro | A migration removes or renames a column that a new database never gets, because an earlier migration creates the table with models and the model of today does not have the column. A warning; -D reflaxe_ruby_strict_migration_models makes it an error. |
| `RHX2062` | `migration-sqlite-existence-ignored` | Compiler or macro | A migration adds a foreign key or a check constraint with ifNotExists. Rails before 8.2 ignores that option on SQLite and can add a second one. A warning; -D reflaxe_ruby_strict_sqlite_existence makes it an error, and -D reflaxe_ruby_no_sqlite_migrations turns it off. |
| `RHX2063` | `route-param-unknown` | Compiler or macro | params().route(name) reads a segment that a route of the action does not have, or that is optional in the route. |
| `RHX2064` | `form-choice-type` | Compiler or macro | A form choice posts a value of another type than the column holds, or a list for a column that holds one value. |
| `RHX2065` | `form-choices-incomplete` | Compiler or macro | A <select>, <collection_radio_buttons>, or <collection_check_boxes> does not say how to make its choices from options. |
| `RHX2066` | `text-html-in-attribute` | Compiler or macro | A text whose key ends with _html is the value of an attribute. Rails does not escape it, so a quote in it ends the attribute. |
| `RHX2067` | `cache-key-unchanged` | Compiler or macro | The key of a <cache> is a model without updated_at, so a change of the record does not change the key. |
| `RHX2068` | `cache-key-locale` | Compiler or macro | A <cache> has a translated text, and its key does not have the locale. |
| `RHX2069` | `cache-value-type` | Compiler or macro | The type of a cached value does not survive the cache: a model, a class instance, a function, Dynamic, or a null value. |
| `RHX2070` | `json-record` | Compiler or macro | render({json: ...}) gets a model, so Rails sends all its columns. -D reflaxe_ruby_strict_json makes the warning an error. |
| `RHX2071` | `json-value` | Compiler or macro | render({json: ...}) gets a Map, an enum, a Haxe Date, a class instance, or another value that a JSON client cannot use. -D reflaxe_ruby_strict_json makes the warning an error, and also refuses Dynamic. |
| `RHX2072` | `json-field` | Compiler or macro | A field of the structure in asJson(record, Type) is not a column, association or method of the model, has another type, or cannot be null. |
| `RHX2073` | `json-body` | Compiler or macro | The type in jsonBody(Type) has a field that the JSON body of a request cannot give: a Date, a Map, a class, Dynamic, a list with null, or a structure that contains itself. |
| `RHX2074` | `markup-ignored` | Compiler or macro | A tag in a view has an attribute or content that Rails cannot print for it, such as a class on <partial>. -D reflaxe_ruby_strict_markup makes the warning an error. |
| `RHX2075` | `json-api` | Compiler or macro | A function of a JsonApi has no route in the app, or its action renders or reads another type than the function says. |
| `RHX2076` | `artifact-class-runtime-use` | Compiler or macro | Ruby code names a Rails artifact class that has no runtime constant. Use a compile-time reference such as Template.of or a typed null local. For a type check, checked cast or catch clause, choose a class that RailsHx emits. The warning becomes an error with -D reflaxe_ruby_strict_erased_values. |
| `RHX3001` | `route-helper-missing` | Hint for a Haxe type error | Routes has no such helper. Add the route and run hxruby:gen:routes, or correct the name. |
| `RHX3002` | `route-param-missing` | Hint for a Haxe type error | A route helper call does not pass a path param. |
| `RHX3003` | `route-helper-extra-argument` | Hint for a Haxe type error | A route helper call passes more arguments than the path has params. |
| `RHX3004` | `render-local-missing` | Hint for a Haxe type error | A render does not pass a local that the template requires. |
| `RHX3005` | `render-local-undeclared` | Hint for a Haxe type error | A render passes a local that the locals type of the template does not declare. |
| `RHX3006` | `model-attribute-unknown` | Hint for a Haxe type error | An attributes object (where, create, update) names a field that is not a model column. |
| `RHX3007` | `model-column-unknown` | Hint for a Haxe type error | A model or field reference names a column that the model does not declare. |
| `RHX3008` | `template-local-undeclared` | Hint for a Haxe type error | A template reads a local that its locals type does not declare. |
| `RHX3009` | `markup-literal-unterminated` | Hint for a Haxe type error | Haxe did not find the end of the markup of a view. A self-closing outer tag with a < in an attribute, as in Template<Locals>, needs a closing tag or a fragment around it. |
| `RHX3010` | `model-attribute-type` | Hint for a Haxe type error | An attributes object (where, create, update) gives a column a value of another type. |
| `RHX3011` | `text-key-missing` | Hint for a Haxe type error | The code reads a key that the locale file of the default locale does not have at this level. |
| `RHX3012` | `text-value-missing` | Hint for a Haxe type error | The call of a text does not give a value of its %{name} parts, or no count for a plural text. |
| `RHX3013` | `text-value-unknown` | Hint for a Haxe type error | The call of a text gives a value that the text of the default locale does not have. |

<!-- diagnostic-codes:end -->

## What Has No Code Yet

This is the first set. A diagnostic that is not in the table has `code`
`null`, and its `file`, `line`, range and `message` are still in the
document. The compiler has about 990 other error sites.

Other limits:

- Only the four tasks above accept `FORMAT=json`. `hxruby:test`, the
  generators and the watch tasks print text.
- The compile server of `hxruby:watch` and `hxruby:dev` does not give JSON.
- A Haxe type error that has no hint has no code. Haxe 4.3 gives its own
  errors no code.
