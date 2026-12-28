# RailsHx Typed Views And HHX

RailsHx gives server-rendered Rails views a TSX-like typed authoring surface.
Authors write valid Haxe methods containing HHX markup. Haxe parses and types
the view, RailsHx lowers its typed markup AST, and the compiler emits ordinary
ActionView ERB.

This is a compile-time authoring layer, not a browser view framework. There is
no virtual DOM, hydration pass, or RailsHx rendering server. Rails still owns
ActionView, helpers, escaping, partials, layouts, caching, request state, and the
final rendered response.

## The Basic Shape

A view is a Haxe class with an HHX `render` method. Each parameter of `render`
is one Rails local:

```haxe
import rails.action_view.HtmlNode;

@:railsTemplate("shared/_card")
class CardView {
	public static function render(eyebrow:String, title:String):HtmlNode {
		return <section class="card">
			<span class="eyebrow">${eyebrow}</span>
			<h2>${title}</h2>
		</section>;
	}
}
```

The source looks and composes like typed JSX/TSX, but its destination is a
server-rendered `_card.html.erb` partial. A caller that omits `title`, passes a
non-`String` value, references an unknown local, or breaks the HHX structure
fails during Haxe compilation.

`@:railsTemplateAst("render")` is optional when the method has the name
`render`. Write it when the method has a different name.

## What The Compiler Can Check

| Surface | Compile-time value |
| --- | --- |
| Haxe and HHX syntax | Parser-valid Haxe, a balanced HHX tree, and valid embedded expression syntax. |
| Embedded values | `${...}` expressions, conditions, loops, and view-local helper calls use normal Haxe type checking. A function, object literal, or block inside `${...}` is lowered as Ruby in the template's own scope: it reads template locals and `locals.field` by their ERB names, and its own locals never take the name of an ERB local. A view-local helper call in such a form is replaced by the helper's body, and each argument runs once. A helper that calls itself is the compile error `RHX2035`. |
| View state | `++`, `--`, and assignments in `${...}` have the warning `RHX2037`. See [A View Does Not Change State](#a-view-does-not-change-state). |
| Locals and assigns | Typedefs and model types provide required fields, nullability, completion, and refactorable member access. |
| Rails helpers | Supported HHX tags such as forms, links, partials, content slots, Turbo helpers, and formatting helpers validate their known argument shapes. |
| Templates and layouts | `Template.of(ViewClass)` and `Template.layout(ViewClass)` prove that a Haxe-owned view class exists and owns a template path. `Template.of(ViewClass)` also reads the locals type from the view, so each render call checks its locals against that view. |
| Partials and components | Typed locals objects and `Component<TLocals>` contracts catch missing or wrongly typed composition inputs and invalid slot names. `Component.of(ViewClass, slot)` reads the locals type from the view; see [Locals Checks](railshx-components-guide.md#locals-checks). |
| Routes and model/form fields | Generated route helpers and model field refs replace many repeated strings and catch supported rename or schema drift. |
| Form scope | Inside `<form_with scope=${Model.railsParamKey}>`, a field tag rejects a field or attachment ref of another model. See [Form Fields Belong To The Form Scope](#form-fields-belong-to-the-form-scope). |
| Script, URL, and CSS sinks | A URL must also fix its host; see [The Host Of A URL](#the-host-of-a-url). A `String` expression is rejected in `<script>`/`<style>` bodies, `javascript_tag` content, `on*` handlers, URL positions such as `href` or `<link_to url=...>`, script and asset-helper sources, and `style`, `srcdoc`, and `srcset` attributes. Literals, route helpers, `SafeUrl`, `TrustedScript`, `SafeCss`, and `SafeSrcset` are accepted where they apply. |
| Existing ERB | `Template.existing(...)` and `Component.existing(...)` check discoverable Rails-owned files while keeping their Haxe locals boundary typed. |

The compiler then emits recognizable Rails constructs such as `render partial:`,
`form_with`, `link_to`, `content_for`, `capture`, and normal ERB control flow.
Ruby-owned code and helpers can consume the output as ordinary Rails artifacts.

## Template References Carry The Locals Type

The macro `Template.of(CardView)` reads the locals type from the `render`
method, so the caller does not write the type. Below, `CardView` has
`render(locals:CardLocals)`, and the type is `Template<CardLocals>`:

<!-- compile: action -->
```haxe
// Checked against CardLocals. No ascription is necessary.
TurboStreams.replace(target, Template.of(CardView), {eyebrow: "New", title: "Saved"});

// Compile error: "Object requires field title".
TurboStreams.replace(target, Template.of(CardView), {eyebrow: "New"});
```

The render method sets the locals type in one of three ways:

| Render method | Locals type |
| --- | --- |
| `render(locals:CardLocals)` | `CardLocals` |
| `render(count:Int, ?note:String)` | `{count:Int, ?note:String}`: each parameter is one Rails local |
| `render()` | `{}`: the template reads no locals |

An ascription such as `(Template.of(CardView) : Template<CardLocals>)` still
compiles and emits the same Ruby, but it is redundant. An ascription that does
not match the view is a compile error at the `Template.of` call:

<!-- error: ascription-mismatch -->
```text
Template.of(CardView) is Template<views.CardLocals>, not Template<views.RowLocals>.
The locals type comes from CardView's @:railsTemplateAst method. Remove the
ascription or make it match.
```

A `<partial>` tag also takes the view class itself, so most tags need no
`Template.of`: `<partial template=${CardView} locals=${{title: "Saved"}} />`. The
locals must have the names and the types of the `render` function of the view.

Haxe cannot read an ascription in a self-closing outer tag. The Haxe lexer finds
the end of markup before RailsHx sees it, and after the `<` of
`Template<CardLocals>` it does not accept a last `/>`:

<!-- compile: view -->
```haxe
// Error: "Unterminated markup literal".
return <partial template=${(Template.existing("legacy/card") : Template<CardLocals>)} locals=${{eyebrow: "New", title: "Saved"}} />;

// Write a closing tag, or put the tag in a fragment.
return <partial template=${(Template.existing("legacy/card") : Template<CardLocals>)} locals=${{eyebrow: "New", title: "Saved"}}></partial>;
return <><partial template=${(Template.existing("legacy/card") : Template<CardLocals>)} locals=${{eyebrow: "New", title: "Saved"}} /></>;
```

The same is true for each other `<` in an attribute of that tag. The `hxruby`
Rake tasks print these fixes as a hint after the Haxe error.

The `formatter` haxelib does not know the fragment `<>...</>` and breaks it. It
knows a named tag. `hxruby:install` writes an `hxformat.json` that leaves out the
view directories, also for the formatter of an editor. The install never changes an
`hxformat.json` that the app already has, so add the last pattern there:

```json
{"excludes": ["\\.git", "\\.haxelib", "node_modules", "/views/.*\\.hx"]}
```

The ascribed type matches when it has the same required fields with compatible
types. A different typedef with the same fields is accepted. A type that omits
a required field, adds a required field, or is unrelated is rejected. An
optional field can be absent.

Three boundaries stay with the caller:

- `Template<Dynamic>` is an explicit opt-out. Haxe accepts it for any view.
- A `@:railsTemplate` class without a render method, such as a raw ERB body,
  has no locals type to read. Its `Template.of(...)` reference takes the
  locals type from the call site, as `Template.named(...)` does.
- `Template.existing(...)`, `Template.external(...)` and `Template.named(...)`
  refer to a file or a path, not to a Haxe view. The caller names their locals
  type.

## Structure-Typed Locals

A local can have a structure type, such as `user:{name:String}`. Haxe accepts
any object with these fields: a model, an object of a Haxe class, an extern
Ruby object, or an object literal. The view reads `locals.user.name` as the
Rails method call `user.name`. This is correct for each object.

An object literal is different. It is a Ruby Hash with String keys
(`{"name" => "Ada"}`), and a Hash has no method `name`. If the literal is in
the render call and the view reads a field of it on every render, the call is
compile error `RHX2034`:

<!-- compile: action -->
```haxe
// RHX2034: in Rails, user.name raises NoMethodError.
ViewMacro.renderTemplate(this, Template.of(BadgeView), {user: {name: "Ada"}});
```

Use one of these fixes:

- Pass each field as its own local: `{userName: "Ada"}`.
- Pass an object of a class that declares the fields:
  `class BadgeUser { public var name:String; ... }`.

The compiler reports only a literal that it finds in the render call. The same
Hash from a variable or a function compiles, and Rails raises `NoMethodError`
when the view reads the field. A list of literals for a `<for>` tag is also not
reported. Ordinary Haxe code that a view calls reads both forms.

`-D reflaxe_ruby_string_key_structures` changes this for a structure that only
an object literal can make. The view then reads `user["name"]`, and the literal
is accepted. The rule compares field names over the whole program, so a common
name such as `name` often stays a method call. See
[Fields Of A Structure](profiles.md#fields-of-a-structure).

## A View Does Not Change State

A view shows data. An expression that changes a value makes the page depend on
the order in which the view reads it, so the compiler reports `++`, `--`, and
each assignment in a view or in a view-local helper as `RHX2037`:

<!-- compile: markup -->
```haxe
// RHX2037: the second read shows another number.
<p>${locals.count++} of ${locals.count}</p>

// Write the value that you want to show.
<p>${locals.count} of ${locals.count + 1}</p>
```

It is a warning in major 1, and the generated Ruby does what Haxe does: the
page shows `3 of 4`. Earlier releases printed the value and lost the change, so
the page showed `3 of 3`. `-D reflaxe_ruby_strict_view_state` makes the warning
an error, which becomes the default in the next major release. A change of a
local that the expression itself declares, or of a helper's own argument, is
not reported.

The compiler does not report a call that changes a list (`tags.pop()`). When
such a call is the argument of a view-local helper, it runs once, also when the
helper reads the argument twice or never.

A static variable of a view class has no Ruby constant. A template gets its
initial value, for example `static final SIZES = ["S", "M"];`, also from another
view class. A change of such a variable, and a value that contains a structure
(except a field of it, `CONFIG.size`), raise `NameError` when Rails renders.

## White Space In Labels

A tag that takes a label, such as `<link_to>`, `<button_to>`, `<submit>`, or
`<field_label>`, keeps the white space between two parts: `${first} ${last}` is
`"#{first} #{last}"`. A line break between two parts is one space. White space
before the first part and after the last part is layout, and it is dropped.

## Typed Attribute Names

A constant can also be the name of an attribute. The view, the browser code, and
the browser tests then share one name, and a rename that misses a place does not
compile:

<!-- source: examples/todoapp_rails/src/views/TodoIndexView.hx -->
```haxe
<div class=${TodoHooks.flashClass} ${TodoHooks.flashAttr} role="status" aria-live="polite" hidden></div>
```

The three forms are `${TodoHooks.name}`, `${TodoHooks.name}="text"`, and
`${TodoHooks.name}=${value}`. RailsHx puts the text of the constant into the tag
before it checks the tag. The ERB is the same as for a written name, and each
rule for a written name applies, for example the rules for
[event handlers and URLs](#script-and-url-sinks).

- The name must be a String constant of a class: a `static inline` variable, a
  `static final` variable, or a value of an `enum abstract` over `String`.
- Write the class name, also for a constant of the view class itself.
- A value that is known only when the page renders cannot be a name:

  <!-- error: attribute-name-not-constant -->
  ```text
  [RHX2044] The attribute name in ${...} must be a String constant of a class
  ```

- A typed name that repeats another attribute of its tag is an error.

## Form Fields Belong To The Form Scope

A Rails form builder posts every field under the form scope. `form_with scope:
:todo` with `form.text_area :email` posts `todo[email]`. If `email` is a `User`
column, strong params drop or reject the value and Rails reports nothing at
render time.

When the scope is a typed model key, HHX checks each field tag against the
model of that key:

<!-- error: form-text-area-other-model -->
```haxe
return <form_with url=${Routes.todosPath()} scope=${Todo.railsParamKey} local>
	<text_field name=${Todo.f.title} />
	<text_area name=${User.f.email} />
</form_with>;
```

The `<text_field>` compiles. The `<text_area>` stops the compile:

<!-- error: form-text-area-other-model -->
```text
Rails form field refs must belong to the same model as the typed <form_with>
scope: "email" is a models.User field ref, but the form is scoped to
models.Todo, so Rails would post it as a models.Todo attribute. Use a Todo
field ref such as Todo.f.<field>, or move this field into a form scoped to
User.railsParamKey.
```

The error position is the field ref. For a nullable column, such as a
`Null<String>`, the mistake is warning `RHX2057`, because earlier releases did not
report it. `-D reflaxe_ruby_strict_form_fields` makes it an error. `ParamsMacro.requirePermit` applies the
same rule to the permit list in the controller, so the form and the strong
params agree on one model.

The rule covers every tag that takes a form-builder field name:
`<hidden_field>`, `<field_label>`, `<text_field>`, `<search_field>`,
`<email_field>`, `<password_field>`, `<number_field>`, `<date_field>`,
`<datetime_field>`, `<time_field>`, `<file_field>`, `<text_area>`,
`<check_box>`, `<select>`, `<collection_radio_buttons>`,
`<collection_check_boxes>`, and `<field_errors>`. The matching `H.*` calls
(`H.formWith`, `H.textField`, and the others) build the same nodes and get the
same check. It applies to column refs (`Todo.f.title`, `Todo.fields.title`,
`Todo.titleField`) and to Active Storage attachment refs
(`Profile.attachments.avatar`). Tags nested in other markup inside the form are
checked too. A nested `<form_with>` uses its own scope, and
[`<fields_for>`](#fields-of-an-association) uses the model of its association.

A `<hidden_field>` also takes other attributes, such as `id` and `data-role`. A
form field has no content, and a `<partial>` has no attributes except `template` and
`locals`. Rails cannot print the rest, so the compiler reports it with warning
`RHX2074`. `-D reflaxe_ruby_strict_markup` makes it an error.

### Forms Bound To A Record

Add `model=${record}` to bind the form to a record, as in Rails `form_with
model: @todo`:

<!-- compile: view -->
```haxe
return <form_with model=${locals.todo} url=${Routes.todosPath()} local>
	<text_field name=${Todo.f.title} />
	<field_errors name=${Todo.f.title} class="field-error" />
</form_with>;
```

```erb
<%= form_with model: todo, url: todos_path(), scope: :todo, local: true do |form| %>
```

The form builder reads the input values and the `<field_errors>` messages from
the record. A controller that re-renders the form after a failed `save` with
`status: :unprocessable_entity` therefore shows the submitted values and the
validation messages. A form with a scope but no `model` has no `form.object`,
so its `<field_errors>` tags print nothing.

Rails puts the message of a missing required record under the association, not
under its key. For that message, give `<field_errors>` the association ref:
`<field_errors name=${Trip.a.city} />`.

`url` is always required. You can leave out `scope`: HHX takes it from the type
of the record, so a `Todo` record gives `Todo.railsParamKey`. That is the key
that `ParamsMacro.requirePermit` reads. A form without `model` still needs a
`scope`. If the type of the record is not a `@:railsModel` class, the compile
stops with `RHX2043`: HHX does not guess a scope.

You can still write the scope, for example for a record whose params have
another name. A typed scope must name the model of the record. This form
binds a `User` with the key of `Todo`:

<!-- error: form-model-mismatch -->
```haxe
return <form_with model=${locals.user} url=${Routes.todosPath()} scope=${Todo.railsParamKey} local>
	<text_field name=${Todo.f.title} />
</form_with>;
```

<!-- error: form-model-mismatch -->
```text
[RHX2043] <form_with> binds a models.User record, but its scope is the param key of models.Todo.
```

The field rule above applies to a record-bound form too.
`H.formWithModel(...)` builds the same node; its scope argument is required.

#### The Same Form Many Times On One Page

A page can show one edit form for each record. Give each form a `namespace`.
Rails puts it before the `id` of every input and the `for` of every label, so
the ids stay unique. The param names do not change:

<!-- snippet: fragment -->
```haxe
<for ${user in locals.users}>
	<form_with model=${user} url=${Routes.userPath(user.id)} namespace=${"user_" + user.id} local>
		<field_label name=${User.f.name}>Name</field_label>
		<text_field name=${User.f.name} required />
		<submit>Save user</submit>
	</form_with>
</for>
```

The input for user 7 has the id `user_7_user_name` and posts `user[name]`.
Rails reads the value from the record and sends `PATCH`, because the record is
stored. You write no `id`, `for`, `value`, `selected`, or `method`.

The check needs a typed scope and a typed ref. These cases compile as before
and are not checked:

- A string literal scope such as `scope="user"` carries no model. Any field
  ref is accepted in that form. Devise and other Rails-owned forms use this
  shape. Prefer `scope=${Model.railsParamKey}` for a form that a RailsHx model
  owns.
- A string literal field name (`name="terms"`) and a plain `@:railsField`
  marker such as `DeviseFormFields.email` carry no model. They are accepted in
  every form, also in a model-scoped one. Use them for virtual attributes.
- `<submit>` and the standalone `*_tag` helpers (`<text_field_tag>`,
  `<hidden_field_tag>`, and the others) do not post under the form scope.

The check does not change the emitted ERB.

### Fields Of An Association

`<fields_for>` has the inputs of the records of an association. Inside it, the
inputs take the fields of the other model:

<!-- source: test/fixtures/rails_test_helpers/src_haxe/views/EditBoardView.hx -->
```haxe
<fields_for name=${Board.a.cards}>
	<text_field name=${Card.f.title} />
	<field_label name="_destroy">Remove</field_label>
	<check_box name="_destroy" />
</fields_for>
<fields_for name=${Board.a.cards} record=${locals.newCard}>
	<text_field name=${Card.f.title} placeholder="New card" />
</fields_for>
```

```erb
<%= form.fields_for :cards do |card_form| %>
  <%= card_form.text_field :title %>
  <%= card_form.label :_destroy, "Remove" %>
  <%= card_form.check_box :_destroy %>
<% end %>
<%= form.fields_for :cards, new_card do |card_form| %>
  <%= card_form.text_field :title, placeholder: "New card" %>
<% end %>
```

Rails writes the inputs one time for each card, with names such as
`board[cards_attributes][0][title]`, and it adds the hidden `id` of a stored card.
`record` shows one other record, here `Card.build({})` for a new card. A `@:hasOne`
association without a record shows no inputs, so give it a `record` too.

- The form needs `model`. Without a record, Rails gives the inputs other names, so
  the compile stops.
- The model needs
  [`@:acceptsNestedAttributes`](railshx-query-guide.md#nested-attributes). Without it,
  the compiler gives the warning `RHX2056`. An input for `_destroy` needs
  `allowDestroy: true`, and gives the same warning without it.
- `H.fieldsFor(association, record, children)` builds the same node. `record` can be
  `null`.

### Choices From Rows, Enums, And Lists

`<select>`, `<collection_radio_buttons>`, and `<collection_check_boxes>` make one
choice for each row of `options`. `value` names the column that the form posts, and
`label` names the text that a person reads:

<!-- source: test/fixtures/rails_form_choices/src_haxe/views/TripViews.hx -->
```haxe
<select name=${Trip.f.cityId} options=${cities} value=${City.f.id} label=${City.f.name} prompt="Choose a city" class="wide" required />
```

The template has the ordinary Rails helper. Rails selects the value of the record
and escapes each label:

```erb
<%= form.collection_select :city_id, cities, :id, :name, {prompt: "Choose a city"}, {class: "wide", required: true} %>
```

| `options` | Example | Rails helper |
| --- | --- | --- |
| Rows of a relation or an array | `options=${cities} value=${City.f.id} label=${City.f.name}` | `collection_select` |
| Each value of an `enum abstract` | `options=${Priority}` | `select` |
| Texts or numbers | `options=${["S", "M", "L"]}` | `select` |
| `{label, value}` pairs | `options=${sizes}` or `options=${[{label: "Week", value: 7}]}` | `select` or `collection_select` |
| Rows in groups | `options=${regions} group=${Region.a.cities} group_label=${Region.f.name} value=${City.f.id} label=${City.f.name}` | `grouped_collection_select` |

- `value`, `label`, `group`, and `group_label` take a column ref or a function of the
  row: `label=${city -> city.name + " (" + city.nickname + ")"}`.
- An enum value such as `in_review` has the label `In review`. A value that is
  already a text, such as `XL`, keeps it. An Int value uses the name of the constant.
  Write `label=${priority -> ...}` for other texts.
- `prompt` adds a first entry while the record has no value. `include_blank` always
  adds an empty entry. `selected` replaces the value of the record. The radio buttons
  and check boxes take `checked` for that.
- `multiple` on `<select>`, and `<collection_check_boxes>`, post a list of values.
  Give them a field that holds a list, such as `name="cityIds"` for a `has_many`.
- Load the rows in the controller. A query in the view runs each time Rails renders it.

Haxe compares the type of the value with the type of the column. Rails does not. It
stores another value, or it shows no choice as selected:

<!-- error: form-choice-type -->
```text
[RHX2064] <select> posts a value of the type Int, but the column holds models.Priority.
```

A name in quotes has no column type, so Haxe does not check its values.

## Why This Is More Than Template Syntax

Standard Rails ERB can be parsed, linted, rendered in tests, and improved with
third-party typing tools. Its default authoring model does not put markup,
locals, embedded expressions, partial contracts, routes, and model fields into
one statically typed language compilation.

HHX provides several related advantages:

- **Earlier feedback.** Supported markup, syntax, type, helper, locals, route,
  field, and composition mistakes fail before a request renders the template.
- **Editor tooling.** Locals, model values, helpers, components, route refs, and
  shared hooks participate in completion, go-to-definition, and typed renames.
  Between the attributes of a tag, completion lists the attributes of that tag.
- **Typed component composition.** Partial locals and captured ActionView slots
  have explicit contracts instead of relying only on runtime hash keys.
- **Safer refactoring.** Moving or renaming a typed view, field, helper, or
  locals member can produce compiler diagnostics at affected call sites.
- **One typed vocabulary across boundaries.** Server HHX and Haxe-authored
  browser code can share enums, payload types, Turbo targets, DOM hooks, and
  route tokens when that boundary genuinely belongs on both sides.
- **Rails-native runtime behavior.** The result remains ERB and ActionView, so
  Rails helpers, caching, Turbo, existing Ruby partials, logs, and deployment
  tooling keep their normal roles.
- **No client rendering tax.** Typed view authoring does not require React, a
  client component runtime, hydration, or duplicated client-side templates.
- **Reviewable output.** Generated ERB snapshots make lowering changes visible
  and allow Ruby/Rails developers to inspect the deployed artifact.
- **Gradual adoption.** New HHX views can render beside Rails-owned ERB, and
  typed wrappers can consume existing partials without rewriting them first.

## HHX Is TSX-Like, Not React

The useful analogy is lexical and ergonomic: markup is embedded in a typed
language, expressions use `${...}`, and components/locals have typed contracts.
The runtime model is deliberately different.

| TSX in a client framework | RailsHx HHX |
| --- | --- |
| Commonly creates client component or virtual-DOM values | Creates a typed compile-time ActionView AST |
| Usually renders or hydrates in JavaScript | Emits ERB rendered by Rails on the server |
| Uses framework component/runtime semantics | Uses Rails helpers, partials, layouts, capture, and Turbo |
| Ships the view framework to the browser | Adds no HHX view runtime to the browser |

RailsHx components are typed partial composition over ActionView. See
[RailsHx Components](railshx-components-guide.md) for typed locals and captured
slot content.

## Script And URL Sinks

Rails HTML-escapes `<%= value %>`. That protects element text and ordinary
attribute values. It does not protect a value that the browser reads as script
or as a URL, so HHX fails closed there:

<!-- compile: markup -->
```haxe
// Rejected: each of these puts a String where the browser runs script.
<script>window.name = "${locals.name}";</script>
<javascript_tag content=${locals.code} />
<button onclick=${locals.code}>Run</button>
<a href=${locals.website}>Website</a>
<link_to text="Website" url=${locals.website} />

// Accepted.
<script>window.ready = true;</script>
<button data-name=${locals.name} onclick="greet(this.dataset.name)">Greet</button>
<link_to text="Todos" url=${Routes.todosPath()} />
<a href=${"/todos/" + locals.slug}>Todo</a>
<a href=${SafeUrl.checked(locals.website)}>Website</a>
```

The text of a `<script>` or `<style>` reaches the browser as you write it.
`if (a < b)` and `"<% x %>"` are text there: the generated ERB writes
`<%% x %>`, which Rails prints as `<% x %>`. A `<` before a letter, `/`, or `>`
still starts a tag, and a tag in a script is a compile error. Write `a < b` with
the space, and `<\/p>` in a JavaScript string. An HTML comment `<!-- ... -->` is
dropped, also in a script.

The text `# locals: (...)` is a compile error everywhere in a view. Rails reads
it as a strict-locals comment in every place of a template, and runs the part in
the parentheses. Write `#locals: (...)` or `&#35; locals: (...)`.

`SafeUrl.checked(value)` adds a runtime scheme allow-list and renders `"#"` for
anything else, such as a `javascript:` URL. `SafeUrl.unchecked(value)` and
`TrustedScript.unchecked(value)` are the named escape hatches; the compiler
erases them.

### The Host Of A URL

The source of a view must also fix the host of a URL. The compiler reads a
concatenation from left to right, and the text before the first `String` value
must end the host:

<!-- compile: markup -->
```haxe
// Rejected: "/evil.example" makes the URL "//evil.example", another host.
<a href=${"/" + locals.next}>Next</a>

// RHX2041: ".evil.example" makes the host "example.com.evil.example".
<a href=${"https://example.com" + locals.path}>Docs</a>
// RHX2041: the route is "/*page", and Rails does not escape a glob: "/evil.example" gives "//evil.example".
<a href=${Routes.pagePath(locals.page)}>Page</a>
// RHX2041: rootPath() returns "/", so the URL is "//notes/..." on the host "notes".
<a href=${Routes.rootPath() + "/notes/" + locals.slug}>Note</a>

// Accepted.
<a href=${"/todos/" + locals.slug}>Todo</a>
<a href=${"https://example.com/" + locals.path}>Docs</a>
<a href=${"https://example.com" + Routes.todosPath()}>Todos</a>
<a href=${Routes.rootPath() + "notes/" + locals.slug}>Note</a>
<a href=${Routes.todosPath() + "/" + locals.slug}>Todo</a>
<a href=${(locals.archived ? "/archive/" : "/todos/") + locals.slug}>Todo</a>
```

A number after `"/"` or as a port is accepted. When a link to another host is
intended, use `SafeUrl.checked(...)` on the whole URL.

`Routes.todosPath() + "/" + value` needs the path of the route.
`bundle exec rake hxruby:gen:routes` records it in `Routes.hx`. In a `Routes.hx`
of an earlier release the path is missing, and the compiler rejects the value,
because the helper could return `/`. Run the task again.

Some URLs load content into the page: a stylesheet `<link>`, `<iframe>`,
`<frame>`, `<object>`, `<embed>`, `<base>`, `<turbo_frame>`, and
`<turbo-stream-source>`. `SafeUrl.checked(...)` accepts every host. In a
stylesheet, `<base>`, or a Turbo element that URL can change your page, so the
compiler rejects it. A frame or an embedded document cannot change your page, so
the compiler gives the warning `RHX2041`:

<!-- compile: markup -->
```haxe
// Rejected: a user could select the stylesheet.
<link rel="stylesheet" href=${SafeUrl.checked(locals.themeUrl)} />
// RHX2041: a user could select the page in the frame.
<iframe src=${SafeUrl.checked(locals.videoUrl)}></iframe>

// Accepted.
<link rel="stylesheet" href=${"/themes/" + locals.themeName + ".css"} />
<iframe src=${"https://player.example/embed/" + locals.videoId}></iframe>
// The host was reviewed, for example against a list. The scheme check stays.
<iframe src=${SafeUrl.unchecked(SafeUrl.checked(locals.videoUrl))}></iframe>
```

The target of `<meta http-equiv="refresh">` follows the link rule:
`"0;url=" + Routes.todosPath()` or `"0;url=" + SafeUrl.checked(locals.next)`.
A plain `String` there is the warning `RHX2041`.

An SVG `<set>` or `<animate>` with `attributeName="href"` gives a link another
URL. So `to` and `from` follow the link rule too. `values` is a list of URLs with
`;` between them, and a value with `;` adds a URL:

<!-- compile: markup -->
```haxe
// Rejected: a "javascript:" URL would run when a person clicks the link.
<svg><a href="/start"><set attributeName="href" to=${locals.next} begin="2s" /></a></svg>
// Rejected: a value with ";" adds a URL to the list.
<svg><a href="/start"><animate attributeName="href" values=${SafeUrl.checked(locals.next)} dur="4s" /></a></svg>

// Accepted.
<svg><a href="/start"><set attributeName="href" to=${SafeUrl.checked(locals.next)} begin="2s" /></a></svg>
<svg><a href="/start"><animate attributeName="href" values="/one;/two" dur="4s" /></a></svg>
```

When `attributeName` is `${...}`, a `String` in these attributes is the warning
`RHX2041`.

`-D reflaxe_ruby_strict_url_origins` makes each `RHX2041` warning an error.

### Styles, Documents, And Asset Sources

The same rule covers a `style` attribute, `srcdoc`, `srcset`, and the sources
of script and asset helpers:

<!-- compile: markup -->
```haxe
// Rejected.
<p style=${"color: " + locals.accent}>Note</p>
<iframe srcdoc=${locals.document}></iframe>
<img src="/a.png" srcset=${locals.images} />
<javascript_include_tag src=${locals.scriptName} />
<script src=${SafeUrl.checked(locals.scriptUrl)}></script>
<image_tag src=${locals.avatarUrl} />

// Accepted.
<p style="color: teal">Note</p>
<p style=${SafeCss.declarations({color: locals.accent, zIndex: locals.layer})}>Note</p>
<img src="/a.png" srcset=${SafeSrcset.candidates([{url: SafeUrl.checked(locals.image), descriptor: "2x"}])} />
<javascript_include_tag src="application" />
<image_tag src=${SafeUrl.checked(locals.avatarUrl)} />
```

`SafeCss.declarations` checks property names at compile time and filters each
value when Rails renders the template. A script source takes a literal or
`TrustedScript.unchecked(value)` only, because a scheme check does not make a
user-chosen script file safe. `srcdoc` takes a literal only. The full rule
table is in
[the escape-hatch audit](railshx-escape-hatch-security-audit.md#sinks-that-html-escaping-does-not-protect).

## Honest Limits

HHX only claims what the compiler and typed facades can prove:

- parser-valid HHX does not by itself prove semantic HTML validity,
  accessibility, correct CSS, responsive layout, or browser behavior;
- plain CSS class strings and deliberately open `data-*` attributes are not all
  schema-checked unless a typed shared token owns them;
- external Ruby helpers, database values, authorization state, and dynamic gem
  behavior may still fail at runtime;
- supported helper tags have typed coverage, but an unmodeled Rails helper may
  require a typed extern/facade or an explicit escape hatch;
- generated ERB still needs Rails request/view tests, and user-visible behavior
  still needs browser tests where the compiler cannot prove it;
- a view class is not a runtime value. It compiles to ERB, and Rails mode
  writes no Ruby constant for it. `var view:Class<TodoIndexView> = TodoIndexView;`
  in emitted code, or a runtime call such as `TodoIndexView.render(...)`,
  would raise `uninitialized constant` when it runs. The compiler prints a
  warning at that position, and `-D reflaxe_ruby_strict_erased_values` makes
  it a compile error. The error becomes the default in the next major
  release. Pass the class to a compile-time API
  (`Template.of(TodoIndexView)`), or keep a typed reference with
  `var view:Class<TodoIndexView> = null;`. No runtime value has a view
  class either, so `Std.isOfType(value, TodoIndexView)`, a checked cast
  `cast(value, TodoIndexView)`, and `catch (e:TodoIndexView)` get the same
  warning (code `RHX2076`). The same rule holds for `@:railsRoutes`,
  `@:railsMigration`, `@:railsTest`, and `@:railsMailerPreview` classes. A
  compile sentinel that is itself marked `@:rubyNoEmit` (the todoapp `Main`)
  is not emitted, so it may name them. A use that requires a missing constant for a
  [compile-time-only type](compiler-metadata.md) fails in both profiles.

The todoapp therefore combines compiler diagnostics and snapshots with Rails
runtime tests, real Chromium tests, and a production build. Typed views reduce
the runtime error surface; they do not replace runtime QA.

## Ownership And Adoption

- For RailsHx-owned views, use HHX plus `@:railsTemplateAst(...)` and prefer
  `Template.of(...)` or `Template.layout(...)` references.
- For existing Rails-owned ERB, prefer `Template.existing(...)` or
  `Component.existing(...)` with a precise locals type.
- Use unchecked external template refs only when filesystem validation is not
  possible and document that boundary.
- Treat generated `.html.erb` as a build artifact. Change its Haxe/HHX source
  rather than hand-editing the output.

Continue with the [RailsHx Skeleton And Todoapp Tutorial](railshx-skeleton-and-todoapp-tutorial.md)
for a full page, typed partials, forms, routes, Turbo, and production workflow.

## Evidence

```bash
npm run test:components
npm run test:negative -- rails_views   # mistakes and their messages
npm run test:rails-literal-escaping   # sink rules and the form-scope rule
rake test:rails:runtime
rake todoapp:playwright
rake todoapp:production
```

Compiler snapshots own exact ERB shape and negative fixtures own knowable type
errors. Rails, browser, and production gates own runtime behavior that HHX
compilation cannot establish.
