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
   `zeitwerk:check`.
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

## How To Read A Diagnostic

A compile error has this shape:

```text
examples/todoapp_rails/src/controllers/TodosController.hx:72: characters 76-103 : ParamsMacro.requirePermit field refs must belong to the same model as the typed params root.
```

The parts are: the Haxe file, the line, the character range on that line, and
the message. Open that file at that line. The file is always Haxe or HHX
source, not generated Ruby. The examples in this guide come from the reference
app in this repository; in a generated app the path starts with `src_haxe/`.

Four patterns need a second look:

- **Overload context.** A typo in a `where` or `create` argument prints about
  eight lines. Most of them describe overloads. Find the line that names the
  problem, for example:

  ```text
  { userId : Null<Int>, isCompletd : Bool } has extra field isCompletd
  ```

- **Plain Haxe type errors.** Some checks are ordinary Haxe typing, so the
  message has no Rails word in it. Read them like this:

  | Message | Meaning in a RailsHx app |
  | --- | --- |
  | `Class<routes.Routes> has no field missingPath` | No such route helper. Add the route, then refresh the externs with `bundle exec rake hxruby:gen:routes`. |
  | `Not enough arguments, expected id:rails.routing.RouteParam` | The route helper needs its `id`. |
  | `Object requires field todos` | A partial or Turbo Stream render does not pass a required local. |
  | `views.TodoFormLocals has no field currentUserNam (Suggestion: currentUserName)` | A template uses a local that its locals type does not declare. |
  | `{ … } has no field titel` | No such model column. The braces list the real field names. |
  | `String should be Int` … `For function argument 'userId'` | Wrong argument type, here for a job's `performLater`. |

- **A trailing `Build failure` line.** An HHX markup error is followed by a
  line that points into `RailsInlineMarkup.hx`. Ignore that line. The line
  before it has your file and the real message.
- **A stack trace instead of a position.** Some errors in model metadata
  (`@:validates`, `@:belongsTo` options) are reported today as
  `Uncaught exception` with a compiler stack trace
  (`haxe_ruby-jlqg.65`). For example, a misspelled validation option prints
  `Uncaught exception @:validates unknown option presense.` and then several
  `Called from here` lines. The message text is correct. The last
  `Called from here` line names your model file; find the field there.

### Pretty reporting

Haxe can print the source line with a marker under the failing range. Add
this line to `build.hxml`, or pass it on the command line:

```hxml
-D message.reporting=pretty
```

The same error then prints like this (colour codes removed):

```text
 ERROR  examples/todoapp_rails/src/controllers/TodosController.hx:72: characters 76-103

 72 |   var attrs = ParamsMacro.requirePermit(this.params(), Todo.railsParamKey, [Todo.f.title, User.f.name]);
    |                                                                            ^^^^^^^^^^^^^^^^^^^^^^^^^^^
    | ParamsMacro.requirePermit field refs must belong to the same model as the typed params root.
```

This format is easier for a person. It uses terminal colour codes, so the
default one-line format is usually easier for an agent to parse.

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

A server backtrace points to the generated Ruby or ERB line. Read that line,
find its owner in the table, and change the owner. See
[Debugging Generated Applications](debugging.md).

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

  ```text
  @:railsTemplateAst method body must be a single `return` of HHX markup. This statement would be dropped from the generated ERB, so the template could not see its result. Inline the expression into the markup, pass the value as a typed local, or move it to a static view helper.
  ```

- **A form field outside a form.**

  ```text
  Rails form field helpers must be used inside <form_with> or H.formWith(...).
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

- **No JSON diagnostics and no stable error codes.** `hxruby:check` prints
  compiler text and `[hxruby:check] OK`. An agent must parse the text
  (`haxe_ruby-5ef1.16`).
- **Server backtraces are not mapped to Haxe.** They point to generated Ruby
  or ERB (`haxe_ruby-5ef1.5`).
- **Browser source maps are not emitted** (`haxe_ruby-5ef1.14`).
- **A compile takes seconds.** Batch related edits before each check. See
  [Performance](performance.md).
- **Models know less Haxe than Ruby.** Expect syntax slips, and keep this
  guide in the agent's context.
- **No measurement yet.** The benefit for agents is a hypothesis. This
  repository has no comparison of agent results against plain Rails.
