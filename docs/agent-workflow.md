# Working With Coding Agents

This guide is for people who build a RailsHx application with a coding agent
such as Claude Code or Codex. It gives the work loop, the way to read a
compile error, the slips that agents make most often, and the limits that
exist today.

It is written for application authors. Contributors to the compiler should
read [Testing Strategy And Agent Feedback Loops](testing-strategy.md).

The reasons behind this workflow are in
[Why RubyHx: Built For Coding Agents](why-rubyhx.md#built-for-coding-agents).

## The Loop

1. **Edit the Haxe or HHX source.** In a generated app this is `src_haxe/**`.
2. **Check.** Run:

   ```bash
   bundle exec rake hxruby:check
   ```

   This compiles the Haxe source, syntax-checks the generated Ruby with
   `ruby -c`, and validates the generated-file manifest. On success it prints
   `[hxruby:check] OK`. Add `CLIENT=1` to compile the browser code,
   `ROUTES=1` to refresh the route externs, and `ZEITWERK=1` to run
   `zeitwerk:check`. An agent should add `FORMAT=json` and read the result
   as data: see [Machine-readable output](#machine-readable-output).
3. **Read the first error.** Later errors are often effects of the first one.
4. **Fix the Haxe owner.** Never fix the generated Ruby, ERB, or JavaScript
   file. The next compile overwrites it.
5. **Run the tests.**

   ```bash
   bundle exec rake hxruby:test
   ```

   This compiles first and then runs the ordinary Rails test task.

When the toolchain itself looks wrong, run `bundle exec rake hxruby:doctor`.
It reports versions, build files, and manifest state, and it changes nothing.

Rails still owns its own tasks. Use `bin/rails db:migrate`, `bin/rails test`,
and `bin/rails server` as usual, or the `hxruby:*` wrappers that compile
first.

## Machine-Readable Output

Add `FORMAT=json` to `hxruby:check` (also `hxruby:compile`,
`hxruby:compile:client` and `hxruby:doctor`):

```bash
bundle exec rake hxruby:check FORMAT=json 2>/dev/null
```

Standard output then has exactly one line, a JSON document. The usual text
goes to the error stream. The status is `0` when the check passed and `1`
when it failed.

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

Use it like this:

1. Read `ok`. When it is `true`, continue with the tests.
2. Take the first diagnostic with the severity `error`. Later errors are
   often effects of the first one.
3. Open `file` at `line`. For `source` `haxe` the file is Haxe or HHX source.
4. When `hint` is not `null`, it is the next step. When `code` is not `null`,
   look it up in [Diagnostic Codes](diagnostic-codes.md#codes). Match on the
   code, not on the message text, because the text can change.
5. Fix the Haxe owner and run the check again.

For example, this prints the first error as `file:line: [code] message`:

```bash
bundle exec rake hxruby:check FORMAT=json 2>/dev/null \
  | jq -r '.diagnostics | map(select(.severity == "error")) | first | "\(.file):\(.line): [\(.code)] \(.message)"'
```

The fields, the JSON Schema, the codes and the limits are in
[Machine-Readable Diagnostics And Codes](diagnostic-codes.md). A first set of
diagnostics has a code. The others have `code` `null`, with the position and
the message still in the document.

### Reject Untyped Code

An agent can hide a type error behind `Dynamic`, `cast` or `untyped`, and the
check then says `ok`. Add `-D reflaxe_ruby_strict_types` to `build.hxml` and
`build-client.hxml` to make each of them an error in the app source. An exception
needs `@:rubyAllowUntyped("reason")`, which a reviewer can search for. See
[Strict Types For App Code](strict-types.md).

## How To Read A Diagnostic

The rest of this section is about the text output, which a person reads and
which `FORMAT=json` sends to the error stream.

A compile error has this shape:

<!-- error: permit-attribute-typo -->
```text
examples/todoapp_rails/src/controllers/TodosController.hx:42: characters 45-50 : permit: Todo has no attribute "titel". Did you mean "title"? Declare it with @:railsColumn, or with @:railsExternalAttribute when it is not a column.
```

The parts are: the Haxe file, the line, the character range on that line, and
the message. Open that file at that line. The file is always Haxe or HHX
source, not generated Ruby. The examples in this guide come from the reference
app in this repository; in a generated app the path starts with `src_haxe/`.

Three patterns need a second look:

- **Overload context.** A wrong name or value in a `where` or `create`
  argument prints about eight lines. Haxe itself prints them, one block for each
  overload, and a library cannot change them. Find the line that names the
  problem, for example:

  <!-- error: where-column-typo -->
  ```text
  { isCompletd : Bool } has extra field isCompletd
  ```

  The Rake tasks do this for you. The hint line names the cause and a close
  column name, and `FORMAT=json` gives the whole report as one diagnostic that
  starts with the cause.

- **Plain Haxe type errors.** Some checks are ordinary Haxe typing, so the
  message has no Rails word in it. The Rake tasks add a hint line to the
  known ones: see [What the hints mean](#what-the-hints-mean). Read them like
  this:

  | Message | Meaning in a RailsHx app |
  | --- | --- |
  | `Class<routes.Routes> has no field missingPath`<!-- error: view-route-missing --> | No such route helper. Add the route, then refresh the externs with `bundle exec rake hxruby:gen:routes`. |
  | `Not enough arguments, expected id:rails.routing.RouteParam`<!-- error: route-helper-id --> | The route helper needs its `id`. |
  | `Object requires field todos`<!-- error: partial-local-missing --> | A partial or Turbo Stream render does not pass a required local. |
  | `Unknown identifier : currentUserNam`<!-- error: template-local-typo --> | A view uses a local that is not a parameter of its `render` function. |
  | `views.TodoFormLocals has no field hnt (Suggestion: hint)`<!-- error: locals-type-typo --> | A view uses a local that its locals type does not declare. |
  | `{ … } has no field titel`<!-- error: permit-field-typo --> | No such model column. The braces list the real field names. |
  | `String should be Int`<!-- error: job-argument-type --> … `For function argument 'userId'` | Wrong argument type, here for a job's `performLater`. |

- **Model metadata errors.** Errors in model metadata (`@:validates`,
  `@:belongsTo` options) point at the metadata entry, its argument, or the
  field, and suggest a close name. For example, a misspelled validation option
  prints `@:validates unknown option presense. Did you mean "presence"?`<!-- error: validates-option-typo --> at the
  option.

### What the hints mean

The `hxruby:*` Rake tasks add a hint after a plain Haxe type error that has a
known RailsHx meaning. The compiler error stays as Haxe wrote it. The hint is
one more line after the compiler output:

<!-- error: view-route-missing -->
```text
src_haxe/views/TodoListView.hx:23: characters 21-32 : Class<routes.Routes> has no field missingPath
[hxruby] hint: src_haxe/views/TodoListView.hx:23: `missingPath` is not a route helper. For a new route, add the route and run `bundle exec rake hxruby:gen:routes` to refresh the route externs. For a wrong name, use a helper that the route extern declares.
```

Each hint starts with the file and line of the error that it explains.

<!-- unchecked: the table gives shapes with the placeholder `name`; test/diagnostics_test.rb checks the hint of each code -->
| Hint starts with | The compiler error it follows | What to change |
| --- | --- | --- |
| `` `name` is not a route helper `` | `Class<routes.Routes> has no field name` | Add the route and run `bundle exec rake hxruby:gen:routes`, or use a helper that `Routes.hx` declares. |
| `The route helper needs a value for its` | `Not enough arguments, expected id:rails.routing.RouteParam` | Pass the path param, for example the record id. |
| `The route helper takes one value for each` | `Too many arguments` on a `Routes.*` call | Remove the extra argument. Refresh the route externs if the route changed. |
| `The render does not pass the template local` | `Object requires field name` for the argument `locals` | Add the local to the locals object of the render. |
| `The render passes` | `has extra field name` for the argument `locals` | Remove the local, or declare it in the locals type of the view class. |
| `The template reads` | `views.SomeLocals has no field name` | Correct the name, or declare the field in the locals type. |
| `` `name` is not a column of `` | `models.Todo has no field name`, or `{ … } has no field name` on `Todo.f` | Use a declared model field. For a new column, add a `@:railsColumn` field and a migration. |
| `` `name` is not a model column `` | `has extra field name` in a typed `where` or `create` | Use the camelCase name of a declared model field. The hint gives a close name when there is one. |
| `The value of` | `String should be Null<Bool>` in a typed `where` or `create` | Pass a value of the type that the model field declares. |

The hints have these limits:

- A hint is matched from the compiler text. An error with no known shape gets
  no hint, so no hint does not mean that the error is not about Rails.
- The Rake tasks print hints: `hxruby:compile`, `hxruby:check`, `hxruby:test`,
  the other tasks that compile first, and each rebuild of `hxruby:watch` and
  `hxruby:dev`. A direct `haxe build.hxml` run prints no hints.
- One build prints at most eight hints. Fix the first error and build again.
- The printed hint line shows no code. With `FORMAT=json`, each hint shape
  has a stable code (`RHX3001` to `RHX3013`) in the `code` of its diagnostic.

Errors that RailsHx reports itself need no hint. Each one states the rule and
then the fix in the same message, as in the form-field example under
[Common Slips](#common-slips). Some of them start with a stable code as a
tag, such as `[RHX2003]`: see [Diagnostic Codes](diagnostic-codes.md#codes).

### Pretty reporting

Haxe can print the source line with a marker under the failing range. Add
this line to `build.hxml`, or pass it on the command line:

```hxml
-D message.reporting=pretty
```

The same error then prints like this (colour codes removed):

<!-- error: permit-attribute-typo-pretty -->
```text
 ERROR  examples/todoapp_rails/src/controllers/TodosController.hx:42: characters 45-50

 42 |   var todo = user.todos.build(permit(Todo, [titel, priority, notes]));
    |                                             ^^^^^
    | permit: Todo has no attribute "titel". Did you mean "title"? Declare it with @:railsColumn, or with @:railsExternalAttribute when it is not a column.
```

This format is easier for a person. It uses terminal colour codes, so an
agent should not parse it. `FORMAT=json` reads both formats and gives the same
fields.

## Fix The Owner, Not The Output

| You see a problem in | The owner to change |
| --- | --- |
| `app/models/*.rb`, `app/controllers/*.rb` with a `# Generated by` header | The Haxe class of the same name in `src_haxe/models` or `src_haxe/controllers` |
| `app/views/**/*.html.erb` with a `Generated by RailsHx from @:railsTemplate` header | The HHX view class named in that header |
| `config/routes.rb` with a `Generated by RailsHx from @:railsRoutes` header | The `@:railsRoutes` class named in the header |
| `db/migrate/*.rb` with a `Generated by RailsHx from @:railsMigration` header | The `@:railsMigration` class in `src_haxe/migrations` |
| `app/javascript/railshx/**` | The Haxe client source |
| A file with no generated header | Rails owns it. Edit it directly. |

`.railshx/manifest.json` lists every file that RailsHx owns. The compiler and
the generators refuse to overwrite a file that Rails owns.

A server backtrace has the generated Ruby or ERB line and, after it, the Haxe
line: `app/models/todo.rb:42 (src_haxe/models/Todo.hx:17)`. Change the Haxe
line. For a backtrace that you have as text, run
`bundle exec rake hxruby:trace FORMAT=json < trace.txt`. When a line has no Haxe
place, find its owner in the table. See
[Debugging Generated Applications](debugging.md#haxe-lines-in-ruby-errors).

## Common Slips

These are the mistakes that an agent trained mostly on Ruby tends to make.

- **Ruby names in Haxe source.** Haxe members use camelCase: `isCompleted`,
  `userId`, `todosPath`. The compiler emits `is_completed`, `user_id`, and
  `todos_path`.
- **A string where a reference is required.** Write `Todo.f.title`, not
  `"title"`. Write `to(TodosController, index)`, not `"todos#index"`. Write
  `Template.of(TodoListView)`, not `"todos/list"`.
- **Ruby syntax.** Haxe uses `null`, not `nil`. It has no `unless` and no
  statement modifiers. A function with a value needs `return`. A block is a
  function value: `todos.map(todo -> todo.title)`. String interpolation needs
  single quotes: `'Hello ${name}'`.
- **Raw SQL in a query.** `Todo.where("is_completed = 0")` does not compile.
  The canonical API takes typed fields and values. See the
  [SQL String Policy](railshx-sql-string-policy.md).
- **Logic before the markup in a view.** An HHX view method must be one
  `return` of markup. The compiler rejects anything else:

  <!-- error: view-statement -->
  ```text
  @:railsTemplateAst method body must be a single `return` of HHX markup. This statement would be dropped from the generated ERB, so the template could not see its result. Inline the expression into the markup, pass the value as a typed local, or move it to a static view helper.
  ```

- **A form field outside a form.**

  <!-- error: field-outside-form -->
  ```text
  [RHX2003] Rails form field helpers must be used inside <form_with> or H.formWith(...). A form field tag needs the form builder of its form. Move the tag inside <form_with url=${Routes.todosPath()} scope=${Todo.railsParamKey}>...</form_with>. For a field without a form builder, use a *_tag helper such as <text_field_tag>.
  ```

- **A new route without new externs.** After you add a route, run
  `bundle exec rake hxruby:gen:routes` (or `hxruby:check ROUTES=1`) so that
  `Routes.*Path()` exists.
- **Wrong locals for a template.** `Template.of(TodoListView)` carries the
  locals type that the view declares. Wrong or missing locals fail at the call,
  and an ascription such as `(Template.of(V) : Template<L>)` must match the
  view exactly. Remove an old ascription rather than editing it.
- **An edit to a generated file.** See the section above.
- **Client code for something that Rails can render.** If a normal Hotwire
  app needs no JavaScript for a behaviour, a RailsHx app needs none either.
  Render a partial or broadcast a Turbo Stream.

## Escape Hatches To Avoid

Each of these turns a compile-time check off. An agent that cannot make the
types fit will reach for them. Tell it not to, and review any use by hand.

| Escape hatch | What it turns off | Use instead |
| --- | --- | --- |
| `Template.external("path")` | The check that the Rails template file exists | `Template.of(ViewClass)` for HHX views; `Template.existing("path")` for Rails-owned ERB |
| `SafeUrl.unchecked(value)` | The URL scheme check on link and form targets | A route helper, or `SafeUrl.checked(value)` |
| `@:railsAllowRawErb` | The rule that RailsHx-owned views are typed HHX | HHX tags; keep raw ERB only in Rails-owned files |
| `Dynamic` | All type checks on that value | A typedef, an enum, an extern, or a typed facade |
| `cast` | The type check at that expression | Fix the type, or add a typed conversion |

Other names with `unchecked`, `external`, or `raw` in them have the same
purpose. The full list and its security rules are in the
[Escape Hatch Security Audit](railshx-escape-hatch-security-audit.md). No
compiler setting rejects `Dynamic` or `cast` in application code today, so
this rule depends on review.

## The Generated `AGENTS.md` And `CLAUDE.md`

`hxruby:gen:app` and `bin/rails generate hxruby:install` write an `AGENTS.md`
file into the application. Agents that read `AGENTS.md` get these rules
without more setup:

- the development loop commands (`hxruby:start`, `hxruby:dev`, `hxruby:check`,
  `hxruby:doctor`, `hxruby:test`);
- generated files are build output and must not be edited by hand;
- how to read a compile error;
- the common slips and the escape hatches from this guide, in a short form;
- views are typed HHX, not raw ERB strings;
- typed references are preferred over strings;
- normal Hotwire comes before custom JavaScript.

The generators also write a short `CLAUDE.md` that imports `AGENTS.md`,
because Claude Code does not read `AGENTS.md` unaided.

The two files have different rules when a file is already there:

- **`CLAUDE.md`.** The generator writes it only when it is missing, or when it
  is the unchanged file that RailsHx generated. It keeps your own `CLAUDE.md`,
  and a generated one that you changed, also with `--force`. It then prints a
  line that tells you to add `@AGENTS.md` to your file. The install continues.
- **`AGENTS.md`.** The generator keeps the file when it is yours, also with
  `--force`. It writes the RailsHx rules to `docs/railshx/agent_rules.md`
  instead, and prints a line that tells you to point your `AGENTS.md` at that
  file. A new `CLAUDE.md` then imports both files. The generator also keeps a
  generated `AGENTS.md` that you changed; only `--force` replaces that one.

## Limits Today

- **Only a first set of diagnostics has a stable code.** `FORMAT=json` gives
  every diagnostic a file, a line, a range and a message, but most compiler
  errors have `code` `null`. [Diagnostic Examples](diagnostic-examples.md) has
  a mistake, its message, and a fix for most codes. The
  watch tasks and `hxruby:test` print text only.
- **Some Ruby lines have no Haxe line**, such as model declarations and
  migrations. [Debugging](debugging.md#what-a-haxe-line-means) lists them.
- **A compile takes seconds.** Batch related edits before each check. See
  [Performance](performance.md).
- **Models know less Haxe than Ruby.** Expect syntax slips, and keep this
  guide in the agent's context.
- **No measurement yet.** The benefit for agents is a hypothesis. This
  repository has no comparison of agent results against plain Rails.
