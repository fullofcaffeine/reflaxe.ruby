# RailsHx Typed ActiveRecord Query Guide

RailsHx query code should feel like Rails ActiveRecord with Haxe checking the
parts Rails normally discovers at runtime: model fields, association ownership,
field value types, primary-key types, and relation return shapes.

The rule of thumb is simple:

- Keep query chains Rails-shaped: `all`, `distinct`, `select`, `where`, `rewhere`, `includes`,
  `preload`, `joins`, `leftJoins`, `eagerLoad`, `order`, `reorder`, `limit`, `offset`, `lock`, `pluck`, `minimum`,
  `maximum`, `sum`, `average`, `find`, `findBy`, `exists`, `count`, `first`,
  `last`, and `toArray`.
- Use macro facades for query results whose Haxe return type depends on more
  than one field: `Projection.pluck(...)` for named multi-field rows,
  `Projection.group(...)` and `Projection.aggregate(...)` for totals, and
  `Group.count(...)` for typed grouped counts.
- Put type information at the Haxe boundary: `@:railsColumn`, associations, field
  refs such as `Todo.f.title`, and association refs such as `Todo.a.user`.
- Let the compiler lower Haxe names to Rails names: `externalId` becomes
  `external_id`, `isCompleted` becomes `is_completed`, and `Todo.a.user` becomes
  `:user`.
- Cross from lazy relation to loaded data intentionally with `toArray()` when a
  controller/template needs an `Array<Todo>`.

For the rationale behind the implemented multi-field projection and grouped-count
APIs, see [RailsHx Multi-Field Projection And Grouping Design](railshx-projections-grouping-design.md).

## Model Setup

Typed queries start with typed ActiveRecord models:

```haxe
@:railsModel("todos")
class Todo extends rails.active_record.Base<Todo> {
	@:railsColumn({index: true})
	public var title:String;

	@:railsColumn({defaultValue: false})
	public var completed:Bool;

	@:railsColumn({index: true, unique: true})
	public var externalId:String;

	@:railsColumn({index: true})
	public var userId:Int;

	@:belongsTo({optional: false, foreignKey: "userId", inverseOf: "todos"})
	public var user:rails.ActiveRecord.BelongsTo<User>;

	public static function incomplete() {
		return Todo.where({completed: false});
	}
}
```

The compiler uses this metadata to generate typed query stubs and Rails-native
Ruby model output. App code does not define a parallel query runtime.

### Model Metadata Diagnostics

The compiler checks the model metadata and stops the build when it finds a
mistake. Each error is reported at your source: the metadata entry, the
metadata argument, or the field. For a typo in a name, the message suggests the
closest declared name.

<!-- error: validates-option-typo foreign-key-typo inverse-typo -->
```text
models/Todo.hx:20: characters 25-29 : @:validates unknown option presense. Did you mean "presence"? Supported options: presence, uniqueness, ...
models/Todo.hx:17: characters 44-51 : @:belongsTo field user requires a @:railsColumn foreign key named usrId. Did you mean "userId"? ...
models/Todo.hx:17: characters 65-72 : @:belongsTo option inverseOf on Todo.user names "todoz", but User has no association with that name. Did you mean "todos"? ...
```

The association options are checked as follows:

| Option | Check |
| --- | --- |
| `dependent` | Must be `destroy`, `deleteAll`, `nullify`, `restrictWithError`, or `restrictWithException`. Not valid on `@:belongsTo`. |
| `optional` | Must be a `Bool` literal. Only valid on `@:belongsTo`. |
| `foreignKey` on `@:belongsTo` | Must name an `Int` `@:railsColumn` field of the same model. Without the option, the key is `<field>Id`. A migration from the model uses the same column and the table of the associated model. With `primaryKey`, the key has the type of that column. |
| `foreignKey` on `@:hasMany`/`@:hasOne` | Must name a `@:railsColumn` field of the target model. Not checked on a `through` association, or when the target declares no columns. |
| `inverseOf` | Must name an association of the target model, and not the association itself. If that association leads to a third model, the compiler gives warning `RHX2045`, because Rails accepts it and later returns a record of the wrong model. |
| `through` | Must name another association of the same model. Not valid on `@:belongsTo`. |
| `source` | Must name an association of the model that the `through` association points to. Not valid on `@:belongsTo`. Without the option, Rails looks for the singular of the association name and then for the name itself; the compiler reports when that model has neither. |
| `counterCache` | `true` or the name of an `Int` column. Valid on `@:belongsTo`, where the column is on the target model, and on `@:hasMany`, where it is on the same model. With `true`, the column is `<model>s_count` for `@:belongsTo` and `<association>_count` for `@:hasMany`. |
| `touch` | `true` or the name of a date or time column of the target model. Valid on `@:belongsTo` and `@:hasOne`. `true` on a target without timestamps gives warning `RHX2045`, because Rails then does nothing. |
| `primaryKey` | Must name a column with the type of the foreign key. The column is on the target model for `@:belongsTo`, and on the same model for `@:hasMany` and `@:hasOne`. |
| `polymorphic` | Must be `true`. Only valid on `@:belongsTo`. See [Polymorphic Associations](#polymorphic-associations). |
| `as` | Must name a polymorphic `@:belongsTo` of the target model. Only valid on `@:hasMany` and `@:hasOne`. |
| `className` | Must have the shape of a Ruby constant path, such as `User` or `Billing::Invoice`. The compiler does not check that the class exists, because Rails resolves it at runtime and the class can be Rails-owned. |

A name can be written as the Haxe field name (`userId`) or as the Ruby name
(`user_id`).

The checks that read another model apply only when that model is Haxe-owned.
An `extern` `@:railsModel` class is a contract for a Rails-owned model: its
associations and columns are in Ruby, so the compiler accepts `inverseOf`,
`source`, and `foreignKey` values that point at it as written. Rails then
checks them at runtime. The options `counterCache`, `touch`, and `primaryKey`
are different: when the contract declares columns, the column that they use must
be one of them.

Every query form in this guide also works on such a contract. The compiler
emits no Ruby for it, and `hxruby:adopt --schema --models` writes it for a
model whose Ruby file already exists. See
[Rails-owned models](railshx-gradual-adoption.md#rails-owned-models).

A mistake that Rails reports itself, at load or at first use, is a compile
error. A mistake that Rails does not report is a warning, and
`-D reflaxe_ruby_strict_associations` makes it an error:

<!-- error: inverse-other-model -->
```text
[RHX2045] @:hasMany option inverseOf on User.todos names "reviewer", but Todo.reviewer leads to Team, not back to User.
```

Rails options that this metadata does not support yet (for example
`source_type`, `autosave`, and `validate`) are rejected as unknown options.
They are not passed through unchecked.

### Counters, Touch, and Other Keys

<!-- source: test/fixtures/rails_association_options/src_haxe/models/Post.hx -->
```haxe
@:belongsTo({
	primaryKey: "handle",
	foreignKey: "authorHandle",
	inverseOf: "posts",
	counterCache: true,
	touch: "lastPostAt"
})
public var author:BelongsTo<Author>;
```

```ruby
belongs_to :author, primary_key: "handle", foreign_key: "author_handle", inverse_of: :posts, counter_cache: true, touch: :last_post_at
```

`Author` must declare `handle:String`, `postsCount:Int`, and a date or time
column `lastPostAt`. In plain Rails, a missing `posts_count` column is an SQL
error at the first `Post.create`:

<!-- error: counter-column-missing -->
```text
@:belongsTo option counterCache on Todo.user names "todos_count", but User has no @:railsColumn field with that name. Declare `@:railsColumn({defaultValue: 0}) public var todosCount:Int;` on User
```

A migration that RailsHx derives from the model writes a key with `primaryKey`
as a plain column, because a database foreign key to a column other than `id`
needs a unique index on that column first. Add the constraint with
`AddForeignKey` if you want it.

### Nested Attributes

A form can save a record together with the records of an association. Put
`@:acceptsNestedAttributes` on the association:

<!-- source: test/fixtures/rails_test_helpers/src_haxe/models/Board.hx -->
```haxe
@:hasMany
@:acceptsNestedAttributes({allowDestroy: true, rejectIf: "allBlank", limit: 3})
public var cards:HasMany<Card>;

@:hasOne
@:acceptsNestedAttributes({updateOnly: true, rejectIf: withoutColor})
public var cover:HasOne<Cover>;

function withoutColor(values:NestedValues<Cover>):Bool {
	return values.isBlank(Cover.f.color);
}
```

```ruby
accepts_nested_attributes_for :cards, allow_destroy: true, reject_if: :all_blank, limit: 3
accepts_nested_attributes_for :cover, update_only: true, reject_if: :without_color
```

| Option | Effect |
| --- | --- |
| `allowDestroy: true` | A record with `_destroy` is deleted. Without it, Rails ignores `_destroy`. |
| `rejectIf: "allBlank"` | Rails ignores a new record whose values are all empty. |
| `rejectIf: withoutColor` | Rails ignores a record for which this method of the model returns true. The method takes the `rails.active_record.NestedValues` of the other model, or no argument. |
| `limit: 3` | Rails raises `rails.active_record.TooManyRecords` for more records, and saves nothing. Only for `@:hasMany`. |
| `updateOnly: true` | Rails changes the present record and does not replace it. Not for `@:hasMany`. |
| `external: true` | Ruby code of the app accepts the attributes, for example an initializer. RailsHx writes no Ruby. It stands alone, and a Rails-owned model can have it. |

The form uses [`<fields_for>`](railshx-typed-views.md#fields-of-an-association), and
the action permits the names:

<!-- source: test/fixtures/rails_test_helpers/src_haxe/controllers/BoardsController.hx -->
```haxe
Board.find(params().route("id")).update(ParamsMacro.requirePermit(params(), Board.railsParamKey, [Board.f.title], {
	cardsAttributes: [
		Card.f.id,
		Card.f.title,
		"_destroy",
		{stepsAttributes: [Step.f.id, Step.f.title, "_destroy"]}
	],
	coverAttributes: [Cover.f.color]
}));
```

In the form, put a `<fields_for>` inside another one for the records of a record.

A form, a permit list or test params for an association that does not accept the
attributes give a warning. So does `_destroy` without `allowDestroy`:

<!-- error: nested-attributes-not-accepted -->
```text
[RHX2056] User.todos does not accept nested attributes, so Rails cannot save todosAttributes. Add @:acceptsNestedAttributes to todos, or @:acceptsNestedAttributes({external: true}) when Ruby code of the app accepts them.
```

`-D reflaxe_ruby_strict_nested_attributes` makes it an error. The check is silent for
a Rails-owned model, and for a model with `@:rubyInclude`, `@:rubyPrepend`,
`@:rubyExtend` or `@:railsClassMacro`: their Ruby code can accept the attributes.
For Ruby code in another place, write `external: true`.

`create`, `createBang`, `build` and `update` take the same attributes from Haxe
code, with the types of the columns of the other model:

<!-- source: test/fixtures/rails_test_helpers/src_haxe/test_haxe/HelperChecks.hx -->
```haxe
var board = Board.create({
	title: "Plan",
	cardsAttributes: [{title: "One", assignedTo: "Ada"}, {title: "Two", state: Done}],
	coverAttributes: {color: "red"}
});
```

```ruby
Board.create(title: "Plan", cards_attributes: [{title: "One", assigned_to: "Ada"}, {title: "Two", state: "done"}], cover_attributes: {color: "red"})
```

A record can also have an `id`, and `_destroy` when the association allows it. To
make the list from other values, use an array comprehension in the call:
`[for (name in names) {title: name}]`.

When the other model accepts nested attributes too, its records take them, at each
level. The permit list above has the same shape:

<!-- source: test/fixtures/rails_test_helpers/src_haxe/test_haxe/HelperChecks.hx -->
```haxe
var board = Board.create({
	title: "Plan",
	cardsAttributes: [
		{title: "One", stepsAttributes: [{title: "Draw", doneBy: "Ada"}, {title: "Build"}]}
	]
});
```

A model that is already outside the record gives only its columns there. So a card
inside a board cannot have a board with cards.

### Polymorphic Associations

A polymorphic `belongs_to` can point at a row of more than one model. In Haxe,
its type is an interface, and each target model implements it:

```haxe
// models/Commentable.hx
@:rubyNoEmit
interface Commentable {
	public var id:Int;
	public var title:String;
}

// models/Comment.hx
@:railsColumn
public var commentableId:Int;

@:railsColumn
public var commentableType:String;

@:belongsTo({polymorphic: true})
public var commentable:BelongsTo<Commentable>;

// models/Post.hx: class Post extends rails.active_record.Base<Post> implements Commentable
@:hasMany({as: "commentable", dependent: "destroy", inverseOf: "commentable"})
public var comments:HasMany<Comment>;
```

```ruby
belongs_to :commentable, polymorphic: true
has_many :comments, as: :commentable, dependent: :destroy, inverse_of: :commentable
```

`@:rubyNoEmit` keeps the interface in Haxe. Queries and attributes take the
record itself, so the id and the type cannot disagree:

```haxe
Comment.create({commentable: post, body: "Hi"});
Comment.where({commentable: post}).count();
for (comment in Comment.includes(Comment.a.commentable)) {
	Sys.println(comment.commentable.title);
	var post = Std.downcast(comment.commentable, Post); // null for a photo
}
```

```ruby
Comment.create(commentable: post, body: "Hi")
Comment.where(commentable: post).count()
```

The compiler checks that:

- the model declares `<name>Id` (or `foreignKey`) and a `String` `<name>Type`
  column;
- each model with `as: "<name>"` implements the interface, uses the same key
  column, and has an `id` of the type of that key;
- each of these models has the columns that `counterCache` and `touch` on the
  polymorphic side need;
- `joins` and `eagerLoad` do not get a polymorphic association. Rails raises
  `EagerLoadPolymorphicError` for it. Use `includes` or `preload`.

Limits:

- The type of a stored row is a text in the database. A row that Ruby code
  wrote for a model that does not implement the interface is not seen by Haxe.
- `Std.downcast` tests one model at a time. The compiler does not tell you when
  a new model implements the interface and a list of tests is incomplete.
- `commentableType` is a plain `String` column. Prefer the record to a
  hand-written type name.
- `source_type`, and a `primaryKey` on either side, are not supported.
- The `joins` check does not see an association ref that is stored in a
  variable first.

A model-derived migration writes both columns as
`t.references :commentable, polymorphic: true, null: false`. Two columns with
different options stay two plain columns.

## Column Types

A migration with `models: [...]` writes one column for each `@:railsColumn` field.
`dbType` names the column type. Without `dbType`, the type comes from the value that
the Haxe type holds:

| Haxe type | Column type |
| --- | --- |
| `String` | `string` |
| `Int`, `UInt` | `integer` |
| `Float`, `Single` | `float` |
| `Bool` | `boolean` |
| `ruby.Date` | `date` |
| `ruby.Time`, `rails.active_support.TimeWithZone` | `datetime` |
| `Array<T>`, a structure such as `{city:String}`, `Dynamic` | `json` |
| An `enum abstract`, an `abstract`, or a typedef | The column type of the type below it. An enum over `String` is a `string`. |
| `Null<T>` | The column type of `T`, and the column allows NULL. |
| A type with the name of a column type, such as `typedef Decimal = Float`. The types of pgvector and PostGIS count too. | That column type, here `decimal`. |
| Another type, such as `haxe.Int64`, `Any` or a class | None. Write `dbType`. |

For the last row, the compile stops:

<!-- error: column-without-database-type -->
```text
[RHX2054] @:railsColumn Tag.size has the type haxe.Int64, and RailsHx does not know its column type in the database.
```

`Float` is not exact. Write `dbType: "decimal"` with `precision` and `scale` for
money.

The compiler also compares the column with the Haxe type. It gives `RHX2055` for a
default value that the enum does not have, a default that is not a literal, a
typedef that hides `Null`, a type name that makes another column than its value
needs, and digits on a column that ignores them. It is a warning when the migration
ran in earlier releases, and `-D reflaxe_ruby_strict_model_columns` makes it an
error. A migration that always failed gives an error.

## Criteria Objects

`where({...})` and `findBy({...})` use Haxe object literals checked against
`@:railsColumn` metadata.

```haxe
var relation = Todo.where({
	title: "ship",
	completed: false,
	externalId: "ship-1"
});
```

Generated Ruby stays ordinary ActiveRecord:

```ruby
Todo.where(title: "ship", completed: false, external_id: "ship-1")
```

## Enum Columns

A column with a closed set of values is a Haxe `enum abstract` plus
`@:railsEnum`. The Rails enum names come from the Haxe type, so the two cannot
drift.

```haxe
// models/Role.hx
enum abstract Role(String) {
	var Member = "member";
	var Admin = "admin";
}

// models/User.hx
@:railsColumn({index: true, defaultValue: "member"})
@:railsEnum({validate: true})
public var role:Role;
```

Generated Ruby is the ordinary Rails declaration:

```ruby
enum :role, {member: "member", admin: "admin"}, validate: true
```

In Haxe the attribute is a `Role` everywhere:

```haxe
User.where({role: Admin});                 // where(role: "admin")
User.whereIn(User.f.role, [Member, Admin]); // where(role: ["member", "admin"])
User.create({name: "Ada", role: Admin});   // create(name: "Ada", role: "admin")
user.role == Admin;                        // user.role == "admin"

// Exhaustive: a new Role value is a compile error here until it has a case.
var label = switch (user.role) {
	case Member: "Member";
	case Admin: "Admin";
}
```

`Role.Owner`, `User.where({role: "admin"})`, and `user.role == "admin"` do not
compile. Forms and strong params use the field ref as for any column:
`<select name=${User.f.role} options=${Role} />` and
`ParamsMacro.requirePermit(params(), User.railsParamKey, [User.f.role])`.

### Rules

- **The abstract is backed by `String`, and each value is one Rails enum
  name.** Rails reads an enum attribute as its name, a Ruby String, whatever
  the column stores. An `Int`-backed abstract could never equal that
  attribute, so it is a compile error on a `@:railsEnum` field.
- **A name is a lower snake_case identifier**, because Rails defines `admin?`,
  `admin!`, and the `User.admin` scope from it. Two values with the same
  String are a compile error.
- **An integer column keeps the String-backed abstract and adds `values`.**
  Every value of the abstract needs an entry, no name may be unknown, and no
  two names may share a stored value. Each of these is a compile error.

  ```haxe
  enum abstract TodoPriority(String) {
    var Low = "low";
    var Normal = "normal";
    var High = "high";
  }

  @:railsColumn({defaultValue: 1})
  @:railsEnum({values: {low: 0, normal: 1, high: 2}})
  public var priority:TodoPriority;
  ```

  ```ruby
  enum :priority, {low: 0, normal: 1, high: 2}
  ```

  `Todo.where({priority: High})` still emits `where(priority: "high")`; Rails
  maps the name to the stored integer.
- **`defaultValue` is the database default**, so it is a stored value: a name
  for a string column, an integer when `values` maps to integers. Another
  literal is a compile error. The column type follows the stored values
  (`string` or `integer`) unless `dbType` is set.
- **`validate: true` is the Rails option of the same name.** Without it, Rails
  raises `ArgumentError` when an unknown value is assigned, for example from a
  form. With it, the record is invalid and the form can show the error. On a
  `Null<Role>` field RailsHx emits `validate: {allow_nil: true}`.
- **Leave out `to String` on the abstract** unless you accept that
  `user.role == "admn"` then compiles. For an HTML `value` attribute, add an
  explicit `public inline function toString():String return this;` and call
  it, as `examples/todoapp_rails/src/models/Role.hx` does.

Typed Haxe code cannot build a `Role` from a String. Values that come from
outside (a form, an existing row) are still checked by Rails, not by Haxe:
use `validate: true`, and keep the column free of values the type does not
declare.

The 1.x literal form on a `String` or `Int` field is unchanged:
`@:railsEnum({open: "open", done: "done"}) public var status:String;`. It
emits the same Rails `enum`, but Haxe sees a plain `String`.

## Typed Writes And External Attributes

`create`, `createBang`, `build`, and instance `update` use a schema-derived
optional attribute carrier rather than `Dynamic`. Known model columns are
completed and type-checked in Haxe, then emitted as ordinary Rails keyword
attributes with Ruby column names:

```haxe
var todo = Todo.create({title: "ship", completed: false});
todo.update({completed: true});
```

```ruby
todo = Todo.create(title: "ship", completed: false)
todo.update(completed: true)
```

Checked strong params use a separate nominal path. `ParamsMacro.requirePermit`
returns `PermittedParams<Todo>` backed by the original Rails
`ActionController::Parameters`, and the generated write overload keeps it as a
single positional value:

```haxe
var attrs = permit(Todo, [title]);
Todo.create(attrs);
```

```ruby
attrs = params.require("todo").permit([:title])
Todo.create(attrs)
```

This distinction is intentional: inline Haxe attribute objects are projected
to typed Ruby keywords, while Rails-owned permitted params retain Rails'
indifferent-access keys and permitted-state behavior. Neither path uses
`Dynamic` in the public Haxe contract.

Some gems or framework modules install writable virtual attributes that are not
database columns. Declare those as precisely typed `@:railsExternalAttribute`
fields. They participate in create/build/update completion but do not emit an
accessor, schema fact, query field ref, or migration; the named Ruby/gem owner
must provide the runtime reader/writer. Field-level `@:native` maps a different
Ruby spelling:

```haxe
@:railsExternalAttribute
public var password:String;

@:native("password_confirmation")
@:railsExternalAttribute
public var passwordConfirmation:String;
```

This is an explicit interop boundary, not permission to add arbitrary keys. A
missing runtime owner remains a Ruby integration error, while a missing, extra,
or incorrectly typed Haxe attribute is rejected during compilation.

Invalid fields fail during Haxe compilation:

```haxe
Todo.where({missing: "nope"});
```

Invalid value types fail too:

```haxe
Todo.where({completed: "nope"});
```

## Relation Chaining

Model query methods return `Relation<TModel, TCriteria>`. Relation methods keep
the same criteria type, so checks continue after the first query call:

```haxe
var allOpen = Todo.all()
	.where({status: "open"})
	.order(Todo.f.title.asc())
	.limit(3);

var distinctOpen = Todo.distinct()
	.where({status: "open"})
	.order(Todo.f.title.asc());

var notDone = Todo
	.whereNot({status: "done"})
	.order(Todo.f.title.asc())
	.limit(8);

var assignedNotDone = Todo
	.where({title: "assigned"})
	.whereNot({status: "done"})
	.limit(2);

var openOrDoneByField = Todo
	.whereIn(Todo.f.status, ["open", "done"])
	.order(Todo.f.title.asc())
	.limit(9);

var assignedNotArchived = Todo
	.where({title: "assigned"})
	.whereNotIn(Todo.f.status, ["archived"])
	.limit(2);

var firstTen = Todo.whereBetween(Todo.f.id, 1, 10)
	.order(Todo.f.id.asc());

var assignedOutsideFirstTen = Todo
	.where({title: "assigned"})
	.whereNotBetween(Todo.f.id, 1, 10)
	.limit(2);

var afterFirst = Todo.whereGt(Todo.f.id, 1)
	.order(Todo.f.id.asc());

var assignedNotSmall = Todo
	.where({title: "assigned"})
	.whereNotLte(Todo.f.id, 10)
	.limit(2);

var missingNotes = Todo.whereNull(Todo.f.notes).limit(3);
var assignedWithNotes = Todo
	.where({title: "assigned"})
	.whereNotNull(Todo.f.notes)
	.limit(2);

var emptyOpen = Todo.none()
	.where({status: "open"});

var emptyAssigned = Todo.where({title: "assigned"})
	.none()
	.limit(1);

var reverseOpen = Todo.reverseOrder()
	.where({status: "open"})
	.limit(2);

var reverseAssigned = Todo.where({title: "assigned"})
	.reverseOrder()
	.limit(2);

var readonlyOpen = Todo.readOnly()
	.where({status: "open"})
	.limit(2);

var readonlyAssigned = Todo.where({title: "assigned"})
	.readOnly()
	.limit(2);

var lockedOpen = Todo.lock()
	.where({status: "open"})
	.limit(1);

var lockedAssigned = Todo.where({title: "assigned"})
	.lock(rails.active_record.Lock.forUpdate())
	.first();

var transactionCount:Int = Todo.transaction(function() {
	return Todo.where({status: "open"})
		.lock(rails.active_record.Lock.share())
		.count();
}, {requiresNew: true, isolation: rails.active_record.TransactionIsolation.serializable()});

var nestedIncludes = Todo
	.includes(rails.active_record.Association.nested(Todo.a.user, User.a.todos))
	.where({status: "open"});

var nestedPreload = Todo
	.preload(rails.active_record.Association.nested(Todo.a.user, User.a.todos))
	.limit(2);

var nestedEagerLoad = Todo
	.where({status: "open"})
	.eagerLoad(rails.active_record.Association.nested(Todo.a.user, User.a.todos))
	.limit(2);

var nestedCriteria = Todo
	.joins(Todo.a.user)
	.where({user: {name: "owner"}})
	.limit(3);
var nestedFoundBy:Null<Todo> = Todo.joins(Todo.a.user).findBy({user: {name: "owner"}});
var nestedExists:Bool = Todo.joins(Todo.a.user).exists({user: {id: 1}});

var openOrDone = Todo.where({status: "open"})
	.or(Todo.where({status: "done"}))
	.order(Todo.f.title.asc());

var mergedOpen = Todo.where({status: "open"})
	.merge(Todo.where({completed: false}))
	.limit(7);

var selectedOpen = Todo.select(Todo.f.title)
	.where({status: "open"});

var relation = Todo
	.where({title: "assigned"})
	.rewhere({status: "done"})
	.distinct()
	.order(Todo.f.title.asc())
	.reorder(Todo.f.id.desc())
	.offset(20)
	.limit(5);

var assigned:Null<Todo> = relation.findBy({externalId: "assigned-1"});
```

Generated Ruby:

```ruby
Todo.all().where(status: "open").order(title: :asc).limit(3)
Todo.distinct().where(status: "open").order(title: :asc)
Todo.where.not(status: "done").order(title: :asc).limit(8)
Todo.where(title: "assigned").where.not(status: "done").limit(2)
Todo.where(status: ["open", "done"]).order(title: :asc).limit(9)
Todo.where(title: "assigned").where.not(status: ["archived"]).limit(2)
Todo.none().where(status: "open")
Todo.where(title: "assigned").none().limit(1)
Todo.reverse_order().where(status: "open").limit(2)
Todo.where(title: "assigned").reverse_order().limit(2)
Todo.readonly().where(status: "open").limit(2)
Todo.where(title: "assigned").readonly().limit(2)
Todo.lock().where(status: "open").limit(1)
Todo.where(title: "assigned").lock("FOR UPDATE").first()
Todo.transaction(requires_new: true, isolation: :serializable) { Todo.where(status: "open").lock("FOR SHARE").count() }
Todo.includes({user: :todos}).where(status: "open")
Todo.preload({user: :todos}).limit(2)
Todo.where(status: "open").eager_load({user: :todos}).limit(2)
Todo.joins(:user).where(user: {name: "owner"}).limit(3)
Todo.joins(:user).find_by(user: {name: "owner"})
Todo.joins(:user).exists?(user: {id: 1})
Todo.where(status: "open").or(Todo.where(status: "done")).order(title: :asc)
Todo.where(status: "open").merge(Todo.where(completed: false)).limit(7)
Todo.select(:title).where(status: "open")
assigned = Todo.where(title: "assigned").rewhere(status: "done").distinct().order(title: :asc).reorder(id: :desc).offset(20).limit(5)
assigned.find_by(external_id: "assigned-1")
```

This is still a Rails relation chain. Haxe is only making the relation shape and
field refs visible to the compiler.

`whereNot({...})` is the typed RailsHx spelling for Rails `where.not(...)`.
It reuses the same criteria object as `where({...})`, so common negative
predicates do not need raw SQL strings:

```haxe
var notDone = Todo.whereNot({status: "done"});
```

`whereIn(field, values)` and `whereNotIn(field, values)` cover Rails `IN` /
`NOT IN` predicates without raw SQL strings. The field owner and array element
type are checked by Haxe:

```haxe
Todo.whereIn(Todo.f.status, ["open", "done"]);
Todo.whereNotIn(Todo.f.status, ["archived"]);
```

`whereBetween(field, min, max)` and `whereNotBetween(field, min, max)` cover
Rails range predicates without raw SQL strings. The field owner and endpoint
types are checked by Haxe:

```haxe
Todo.whereBetween(Todo.f.id, 1, 10);
Todo.whereNotBetween(Todo.f.id, 1, 10);
```

Generated Ruby:

```ruby
Todo.where(id: 1..10)
Todo.where.not(id: 1..10)
```

`whereGt`, `whereGte`, `whereLt`, and `whereLte` cover strict and inclusive
comparisons. Their `whereNot*` forms keep negation typed. These lower through
Rails/Arel predicates because strict `>` / `<` comparisons cannot be expressed
faithfully with ordinary Rails hash equality:

```haxe
Todo.whereGt(Todo.f.id, 1);
Todo.whereNotLte(Todo.f.id, 10);
```

Generated Ruby:

```ruby
Todo.where(Todo.arel_table[:id].gt(1))
Todo.where.not(Todo.arel_table[:id].lteq(10))
```

These convenience methods and fluent field predicates use the same compiler
predicate backend as `whereExpr(Expr.field(Todo.f.id).gt(1))`. Prefer the
field-shaped DSL for handwritten code:

```haxe
Todo.where(Todo.f.id.gt(1));
Todo.where(Todo.f.title.lower().eq("ship"));
assigned.whereNot(Todo.f.title.lower().eq("ship"));
```

Use explicit `Expr.*` builders when you need a lower-level compatibility form
or are building framework internals.

`whereNull(field)` and `whereNotNull(field)` cover Rails `nil` predicates
without raw `IS NULL` strings. The field must be typed as `Null<T>`, so
non-nullable fields are rejected by Haxe before Ruby is generated:

```haxe
Todo.whereNull(Todo.f.notes);
Todo.whereNotNull(Todo.f.notes);
```

Generated Ruby:

```ruby
Todo.where(notes: nil)
Todo.where.not(notes: nil)
```

`rewhere({...})` uses the same typed criteria object as `where({...})`, so field
names and field value types are still checked while Rails receives a normal
`rewhere(...)` call:

```haxe
var reassigned = Todo
	.where({title: "assigned"})
	.rewhere({status: "done"});
```

Generated Ruby:

```ruby
Todo.where(title: "assigned").rewhere(status: "done")
```

`distinct()` is intentionally just the Rails relation helper. It returns the
same typed `Relation<TModel, TCriteria>` shape, so criteria and field checks
continue after it:

```haxe
var distinctPage = Todo.distinct()
	.where({completed: false})
	.offset(10)
	.limit(10);
```

Generated Ruby:

```ruby
Todo.distinct().where(completed: false).offset(10).limit(10)
```

`none()` creates or keeps a Rails null relation while preserving the typed
relation shape for subsequent calls:

```haxe
var emptyOpen = Todo.none().where({status: "open"});
var emptyAssigned = Todo.where({title: "assigned"}).none().limit(1);
```

Generated Ruby:

```ruby
Todo.none().where(status: "open")
Todo.where(title: "assigned").none().limit(1)
```

`reverseOrder()` maps to Rails `reverse_order`. RailsHx uses the Haxe-style
method name at the authoring layer and emits the Rails-native snake_case call:

```haxe
var reverseOpen = Todo.reverseOrder().where({status: "open"}).limit(2);
var reverseAssigned = Todo.where({title: "assigned"}).reverseOrder().limit(2);
```

Generated Ruby:

```ruby
Todo.reverse_order().where(status: "open").limit(2)
Todo.where(title: "assigned").reverse_order().limit(2)
```

`readOnly()` maps to Rails `readonly` and keeps the relation typed for further
composition:

```haxe
var readonlyOpen = Todo.readOnly().where({status: "open"}).limit(2);
var readonlyAssigned = Todo.where({title: "assigned"}).readOnly().limit(2);
```

Generated Ruby:

```ruby
Todo.readonly().where(status: "open").limit(2)
Todo.where(title: "assigned").readonly().limit(2)
```

Two comparisons combine with `and` and `or`:

<!-- source: test/fixtures/rails_typed_queries/src_haxe/reports/InvoiceReport.hx -->
```haxe
return Invoice.whereExpr(Invoice.f.totalCents.gte(least)
	.and(Invoice.f.totalCents.lte(most))
	.or(Invoice.f.region.lower().eq(region).and(Invoice.f.disputed.eq(true))))
```

Write each comparison in the call. A chain reads from the left: `a.or(b).and(c)`
is `(a OR b) AND c`.

`or(...)` composes two typed relations for the same model and criteria shape.
The generated Ruby is the normal Rails call, while Haxe rejects a relation from
another model:

```haxe
var openOrDone = Todo.where({status: "open"})
	.or(Todo.where({status: "done"}));
```

Generated Ruby:

```ruby
Todo.where(status: "open").or(Todo.where(status: "done"))
```

`merge(...)` follows the same conservative v1 rule: merge another typed relation
for the same model and criteria shape, and let Rails do the actual scope merge:

```haxe
var mergedOpen = Todo.where({status: "open"})
	.merge(Todo.where({completed: false}));
```

Generated Ruby:

```ruby
Todo.where(status: "open").merge(Todo.where(completed: false))
```

## Field Refs And Order

Use generated field refs for query helpers that need a column identity:

```haxe
import rails.active_record.Group;
import rails.active_record.Order;
import rails.active_record.Projection;

var recent = AuditLog
	.where({eventCount: 1})
	.order(AuditLog.f.eventCount.desc());

var rewritten = Todo.reorder(Todo.f.title.desc()).limit(4);
var stablePage = Todo.order(Order.many([Todo.f.title.asc(), Todo.f.id.desc()])).limit(20);
var caseFolded = Todo.order(Todo.f.title.lower().asc()).limit(20);
var lowerShip = Todo.where(Todo.f.title.lower().eq("ship")).limit(2);
var stableRewrite = Todo
	.where({status: "open"})
	.reorder(Order.many([Todo.f.id.desc(), Todo.f.title.asc()]));
var selected = Todo.select(Todo.f.title).where({status: "open"});

var titles:Array<String> = Todo.pluck(Todo.f.title);
var ids:Array<Int> = Todo.where({status: "open"}).pluck(Todo.f.id);
var rows:Array<{id:Int, title:String}> = Projection.pluck(
	Todo.where({status: "open"}),
	{id: Todo.f.id, title: Todo.f.title}
);
var groupedRows:Array<{status:String, todoCount:Int, userIdSum:Int, averageUserId:Float, minId:Int, maxTitle:String}> = Projection.group(
	Todo.where({status: "open"}),
	Todo.f.status,
	{
		status: Todo.f.status,
		todoCount: Todo.f.id.count(),
		userIdSum: Todo.f.userId.sum(),
		averageUserId: Todo.f.userId.average(),
		minId: Todo.f.id.minimum(),
		maxTitle: Todo.f.title.maximum()
	}
);
var statusCounts:haxe.ds.StringMap<Int> = Group.count(
	Todo.where({status: "open"}),
	Todo.f.status
);
var busyStatusCounts:haxe.ds.StringMap<Int> = Group.countHaving(
	Todo.where({status: "open"}),
	Todo.f.status,
	Todo.f.id.count().gt(1)
);
var userCounts:haxe.ds.IntMap<Int> = Group.count(Todo, Todo.f.userId);
var minId:Null<Int> = Todo.minimum(Todo.f.id);
var latestTitle:Null<String> = Todo.where({status: "open"}).maximum(Todo.f.title);
var totalUserIds:Int = Todo.sum(Todo.f.userId);
var averageUserId:Null<Float> = Todo.where({status: "open"}).average(Todo.f.userId);
```

Generated Ruby:

```ruby
AuditLog.where(event_count: 1).order(event_count: :desc)
Todo.reorder(title: :desc).limit(4)
Todo.order(title: :asc, id: :desc).limit(20)
Todo.order(Todo.arel_table[:title].lower.asc).limit(20)
Todo.where(Todo.arel_table[:title].lower.eq("ship")).limit(2)
Todo.where(status: "open").reorder(id: :desc, title: :asc)
Todo.select(:title).where(status: "open")
Todo.pluck(:title)
Todo.where(status: "open").pluck(:id)
Todo.where(status: "open").pluck(:id, :title).map do |projection_row|
  projection_values = (projection_row.is_a?(Array) ? projection_row : [projection_row])
  {"id" => projection_values[0], "title" => projection_values[1]}
end
Todo.where(status: "open").group(:status).pluck(:status, Todo.arel_table[:id].count, Todo.arel_table[:user_id].sum, Todo.arel_table[:user_id].average, Todo.arel_table[:id].minimum, Todo.arel_table[:title].maximum).map do |projection_row|
  projection_values = (projection_row.is_a?(Array) ? projection_row : [projection_row])
  {"status" => projection_values[0], "todoCount" => projection_values[1], "userIdSum" => projection_values[2], "averageUserId" => projection_values[3], "minId" => projection_values[4], "maxTitle" => projection_values[5]}
end
Todo.where(status: "open").group(:status).count().each_with_object(Haxe::Ds::StringMap.new()) { |grouped_count_entry, grouped_count_map| grouped_count_map.set(grouped_count_entry[0].to_s(), grouped_count_entry[1].to_i()) }
Todo.where(status: "open").group(:status).having(Todo.arel_table[:id].count.gt(1)).count().each_with_object(Haxe::Ds::StringMap.new()) { |grouped_count_entry, grouped_count_map| grouped_count_map.set(grouped_count_entry[0].to_s(), grouped_count_entry[1].to_i()) }
Todo.group(:user_id).count().each_with_object(Haxe::Ds::IntMap.new()) { |grouped_count_entry, grouped_count_map| grouped_count_map.set(grouped_count_entry[0].to_i(), grouped_count_entry[1].to_i()) }
Todo.minimum(:id)
Todo.where(status: "open").maximum(:title)
Todo.sum(:user_id)
Todo.where(status: "open").average(:user_id)
```

The block-local names are allocated by the compiler. The readable base names
shown above gain `__hxN` suffixes whenever necessary, so result conversion
cannot capture or overwrite a Haxe local with the same name.

Prefer `Todo.f.title` over `"title"` for behavior-bearing query code. The string
form may be useful at low-level interop boundaries later, but RailsHx examples
should keep field identity behind generated refs.

`reorder(...)` uses the same typed `Order<TModel>` tokens as `order(...)`, so an
order from another model is rejected before Rails runs. Use `Order.many([...])`
when a stable Rails order needs more than one column; every item in the array
must be an `Order<TModel>`, so mixed-model order lists fail during Haxe
compilation while generated Ruby remains `order(title: :asc, id: :desc)`.

`Expr<TModel, TValue>` is the typed RailsHx expression layer behind field
helpers such as `Todo.f.id.gt(1)`, `Todo.f.title.lower()`, and
`Todo.f.id.count()`. It is intentionally narrower than Arel: app code starts
from generated field refs, while the compiler lowers them to
`Todo.arel_table[:id]` and
`Todo.arel_table[:title].lower`. `lower()` only exists for `String`
fields from the owning model, so `Todo.f.id.lower()` and
`Todo.order(User.f.name.lower().asc())` fail during Haxe compilation.
For the expression, aggregate, and having design contract, see
[RailsHx Query Expression Design](railshx-query-expression-design.md).

`where(predicate)` and `whereNot(predicate)` accept `Predicate<TModel>` values
produced by typed field/expression methods:

```haxe
Todo.where(Todo.f.id.gt(1));
Todo.whereNot(Todo.f.title.lower().eq("ship"));
```

Generated Ruby:

```ruby
Todo.where(Todo.arel_table[:id].gt(1))
Todo.where.not(Todo.arel_table[:title].lower.eq("ship"))
```

This is not a raw SQL escape hatch. Plain strings such as
`Todo.order("LOWER(title) ASC")` remain rejected; future truly raw fragments
must go through explicit `Sql.*` APIs covered by the SQL/string policy.

## Explicit SQL Escape Hatches

Prefer typed builders first. When Rails needs a fragment RailsHx cannot model
yet, use the explicit, searchable `Sql.unsafe*` APIs plus matching relation
methods:

```haxe
import rails.active_record.Sql;

var active = Todo.whereSql(Sql.unsafeWhere("status <> 'archived'")).limit(2);
var notDone = Todo
	.where({title: "assigned"})
	.whereNotSql(Sql.unsafeWhere("status = 'done'"));
var legacyOrder = Todo.orderSql(Sql.unsafeOrder("LOWER(title) ASC")).limit(2);
```

Generated Ruby:

```ruby
Todo.where("status <> 'archived'").limit(2) # railshx:allow-raw-sql-example
Todo.where(title: "assigned").where.not("status = 'done'") # railshx:allow-raw-sql-example
Todo.order("LOWER(title) ASC").limit(2) # railshx:allow-raw-sql-example
```

The escape hatch is still typed around the risky string:

- `whereSql(...)` requires `Sql<Todo, SqlWhere>`.
- `orderSql(...)` requires `Sql<Todo, SqlOrder>`.
- Fragments from another model, the wrong SQL kind, or plain strings such as
  `Todo.whereSql("status = 'open'")` fail during Haxe compilation.

Use this for migration/interop gaps and file a bead for the missing typed
builder when a fragment appears in application code.

`select(...)` uses generated field refs too. It returns a typed relation and
lowers to Rails `select(:field)`, while fields from another model are rejected.

`pluck(...)` preserves the field value type in the returned array. A string
column becomes `Array<String>`, an integer primary key becomes `Array<Int>`, and
fields from another model are rejected by Haxe before Rails runs.

`Projection.pluck(...)` is for named multi-field projections. The spec must be a
non-empty object literal of generated field refs from the source model, or from
a model that the source joins (see
[Queries Over More Than One Model](#queries-over-more-than-one-model)); the
return type is inferred from the object keys and field value types, such as
`Array<{id:Int, title:String}>`. Generated Ruby still uses Rails `pluck(:id,
:title)` plus an inline `map` block that returns named rows instead of
positional arrays.

`Projection.group(...)` is for selected grouped aggregate result rows. The spec
must be a non-empty object literal made from the grouped field and typed
aggregate expressions, usually field helpers such as
`Todo.f.id.count()`. The object keys become the Haxe row field names and the
aggregate expression types become the row value types, so editors can complete
`row.todoCount` as `Int` and `row.maxTitle` as `String`. Generated Ruby remains
Rails-shaped:
`group(:status).pluck(:status, Model.arel_table[:id].count, ...)` plus the same
inline row shaper. v1 rejects arbitrary non-grouped fields to avoid generating
invalid SQL.

`Group.count(...)` is for typed grouped counts. `String` fields return
`haxe.ds.StringMap<Int>`, `Int` fields return `haxe.ds.IntMap<Int>`, and an enum abstract of one of them returns
`Map<TodoStatus, Int>`. A field of another model needs its join in the call. A
Haxe map cannot hold a `Bool`, a date, or a null key, so those fields are
rejected: use `Projection.group(...)`, which takes every key type.

`Group.countHaving(...)` adds a typed aggregate `having` predicate to grouped
counts. The predicate must be a `Predicate<TModel>` produced by typed field or
expression builders such as `Todo.f.id.count().gt(1)`, so raw strings like
`"COUNT(*) > 1"` and predicates from another model are rejected before Ruby is
emitted. The generated Ruby remains ordinary Rails/Arel:
`group(:status).having(Model.arel_table[:id].count.gt(1)).count()`.

Invalid projection/grouping examples fail during Haxe compilation:

```haxe
Projection.pluck(Todo, {id: User.f.id});
Projection.pluck(Todo.where({status: "open"}), {id: Todo.f.id, name: User.f.name});
Projection.pluck(Todo, {});
Projection.group(Todo, Todo.f.status, {status: Todo.f.status, userCount: User.f.id.count()});
Projection.group(Todo, Todo.f.status, {status: Todo.f.status, todoCount: "COUNT(*)"});
Projection.group(Todo, Todo.f.status, {title: Todo.f.title, todoCount: Todo.f.id.count()});
Group.count(Todo, User.f.name);
Group.count(Todo, Todo.f.completed);
Group.countHaving(Todo, Todo.f.status, User.f.id.count().gt(1));
Group.countHaving(Todo, Todo.f.status, "COUNT(*) > 1");
```

`minimum(...)` and `maximum(...)` use the same field refs and return nullable
field values because Rails may not find a row. For example, an integer field
returns `Null<Int>` and a string field returns `Null<String>`.

`sum(...)` and `average(...)` take an `Int` or a `Float` field ref.
`sum(Todo.f.userId)` returns `Int`, and the sum of a `Float` field returns
`Float`. `average(...)` returns `Null<Float>` because Rails may not find a row.
Other fields, such as `Todo.f.title`, are rejected during Haxe compilation.

## Association Refs

Use generated association refs for `includes` and `joins`:

```haxe
var found = Todo
	.includes(Todo.a.user)
	.where({title: "ship", status: "open"})
	.joins(Todo.a.user)
	.order(Todo.f.title.asc())
	.limit(10);
```

Generated Ruby:

```ruby
Todo
  .includes(:user)
  .where(title: "ship", status: "open")
  .joins(:user)
  .order(title: :asc)
  .limit(10)
```

Association refs are owner-typed. `Todo.includes(User.a.todos)` is rejected
because the association belongs to `User`, not `Todo`.

## Queries Over More Than One Model

A column, an order, a group key, and an aggregate can also belong to a joined
model. The call must show the join. The compiler then knows which columns the
query has, and gives each value its type.

### Joined Columns And Orders

<!-- source: test/fixtures/rails_typed_queries/src_haxe/reports/InvoiceReport.hx -->
```haxe
public static function rows() {
	return Projection.pluck(Invoice.joins(Invoice.a.customer).leftJoins(Invoice.a.rep).order(Invoice.f.id.asc()), {
		customer: Customer.f.name,
		number: Invoice.f.number,
		status: Invoice.f.status,
		paidAt: Invoice.f.paidAt,
		rep: Rep.f.name,
		archived: Customer.f.archived
	});
}
```

```ruby
Invoice.joins(:customer).left_joins(:rep).order(id: :asc).pluck(:number, :status, :paid_at, customer: [:name, :archived], rep: :name)
```

`leftJoins` keeps a row that has no associated row. Each value of that
association is then `Null<T>`: here `rep` is a `Null<String>`, and `customer` is
a `String`. For a path of associations, use
`joins(Association.nested(Customer.a.invoices, Invoice.a.rep))`.

`Order.joined` sorts by a column of the joined model:

<!-- source: test/fixtures/rails_typed_queries/src_haxe/reports/InvoiceReport.hx -->
```haxe
public static function page(term:String):Array<String> {
	return [
		for (invoice in Invoice.joins(Invoice.a.customer)
			.includes(Invoice.a.customer)
			.where({customer: {name: term}})
			.order(Order.many([
				Order.joined(Invoice.a.customer, Customer.f.name.desc()),
				Invoice.f.issuedOn.asc(),
				Invoice.f.number.lower().asc(),
				Invoice.f.id.asc()
			])))
			invoice.customer.name + " " + invoice.number
	];
}
```

```ruby
Invoice.joins(:customer).includes(:customer).where(customer: {name: term}).order({customer: {name: :desc}, issued_on: :asc}, Invoice.arel_table[:number].lower.asc, id: :asc)
```

The hash form of `pluck` and `group` fails on Rails 7.2. RailsHx tests it on the
verified Rails line, 8.1.

### Missing Joins

In plain Rails, a query that names a column of an unjoined table fails when it
runs. Haxe reports it where you wrote the column:

<!-- error: query-join-missing projection-join-missing -->
```text
[RHX2049] This query uses columns of the association todos, but does not join it, so the database reports an unknown column. Add `.joins(User.a.todos)` to the query.
Projection.group specs must belong to the same model as the source, or to a model that the source joins in this call. Todo is not joined: add `.joins(User.a.todos)` to the source.
```

`RHX2049` needs the whole query, from the model class to the call that runs it.
It reports nothing when a scope, `merge`, `or`, a default scope, or a relation
in a variable can hold the join.

`Projection` and `Group` need the join in the call itself. When a variable
already holds the join, write it again:
`Projection.pluck(invoices.joins(Invoice.a.customer), {...})`. Rails makes one
SQL join of the two.

### Aggregates Over A Join

A group can have more than one column. Write them as an array literal:

<!-- source: test/fixtures/rails_typed_queries/src_haxe/reports/RevenueReport.hx -->
```haxe
public static function byCustomer() {
	return Projection.group(Customer.leftJoins(Customer.a.invoices).order(Order.many([
		Order.joined(Customer.a.invoices, Invoice.f.totalCents.sum().desc()),
		Customer.f.name.asc()
	])), [Customer.f.id, Customer.f.name], {
		customer: Customer.f.name,
		invoices: Invoice.f.id.count(),
		revenue: Invoice.f.totalCents.sum(),
		average: Invoice.f.totalCents.average(),
		largest: Invoice.f.totalCents.maximum(),
		latest: Invoice.f.issuedOn.maximum()
	});
}
```

```ruby
Customer.left_joins(:invoices).order(Invoice.arel_table[:total_cents].sum.desc, name: :asc).group(:id, :name).pluck(:name, Invoice.arel_table[:id].count, Invoice.arel_table[:total_cents].sum, Invoice.arel_table[:total_cents].average, Invoice.arel_table[:total_cents].maximum, Invoice.arel_table[:issued_on].maximum)
```

The types follow the SQL result:

| Value | Type |
| --- | --- |
| `count()`, `countDistinct()` | `Int`, 0 for no rows |
| `sum()` | `Int` or `Float`, 0 for no rows |
| `average()`, `minimum()`, `maximum()` over `leftJoins`, over a nullable column, or in `Projection.aggregate` | `Null<T>` |
| `average()`, `minimum()`, `maximum()` in another group | `T`, because each group has a row |

The generated Ruby converts a value when a database returns another type. For
example, SQLite returns the latest date of a group as text, and PostgreSQL
returns the sum of a `bigint` column and the average of an `integer` column as a
decimal. `Invoice.average(Invoice.f.totalCents)` is a `Float` for the same
reason: `Invoice.average(:total_cents)&.to_f`.

A join repeats a row of the source for each joined row. Use
`Customer.f.id.countDistinct()` to count the source rows, and do not sum a
column of the source over a `hasMany` join.

An aggregate names the table in SQL. The association must thus have the name of
its table, as `invoices` has. For a `belongsTo` such as `customer`, start the
query from the other model.

The databases do not put null at the same place in an order. PostgreSQL puts it
first for `desc()`, so a customer without an invoice comes first in the example.

### Totals In One Query

`Projection.aggregate` returns one row of totals for a filter. It makes one
query, where a call of `count`, `sum`, and `maximum` makes three:

<!-- source: test/fixtures/rails_typed_queries/src_haxe/reports/RevenueReport.hx -->
```haxe
public static function totals(region:String) {
	return Projection.aggregate(Invoice.where({region: region}).order(Invoice.f.id.asc()), {
		invoices: Invoice.f.id.count(),
		customers: Invoice.f.customerId.countDistinct(),
		revenue: Invoice.f.totalCents.sum(),
		tax: Invoice.f.taxRate.sum(),
		average: Invoice.f.totalCents.average(),
		first: Invoice.f.issuedOn.minimum(),
		lastPaid: Invoice.f.paidAt.maximum()
	});
}
```

```ruby
(Invoice.where(region: region).order(id: :asc).unscope(:order).pick(Invoice.arel_table[:id].count, Invoice.arel_table[:customer_id].count(true), ...) || [])
```

### Subqueries

`whereAssociationIn` keeps the rows whose associated row is in another query. It
is one SQL query without a join, so a `hasMany` association does not repeat a
row, and a scope of the other model works unchanged:

<!-- source: test/fixtures/rails_typed_queries/src_haxe/reports/InvoiceReport.hx -->
```haxe
public static function customersIn(region:String):Array<String> {
	return Customer.whereAssociationIn(Customer.a.invoices, Invoice.where({region: region})).order(Customer.f.name.asc()).pluck(Customer.f.name);
}
```

```ruby
Customer.where(invoices: Invoice.where(region: region)).order(name: :asc).pluck(:name)
```

There is no negative form. In SQL, `NOT IN` finds no rows when the subquery has
a null. MySQL does not accept a `limit` in this subquery.

### Changing A Relation

`unscope(QueryPart.order)` removes one part of a relation. Use it for the total
of a page:

<!-- source: test/fixtures/rails_typed_queries/src_haxe/reports/InvoiceReport.hx -->
```haxe
public static function pageAndTotal():Array<Int> {
	var page = Invoice.open().order(Invoice.f.issuedOn.desc()).limit(1);
	return [
		page.toArray().length,
		page.unscope(QueryPart.limit).unscope(QueryPart.order).count()
	];
}
```

`except([QueryPart.order, QueryPart.limit])` removes more than one part, and
`only([QueryPart.where])` keeps only the parts that it names. Write the parts in
the call.

`QueryPart.where` removes every condition, also one that limits the rows to the
current user. Start from the model again when that is not your intent.

`strictLoading()` makes Rails raise an error when code reads an association that
the query did not load, so a test finds an N+1 query.

### Optimistic Locking

A model with a `@:railsColumn({defaultValue: 0}) public var lockVersion:Int`
uses the optimistic locking of Rails. A save of an old copy raises
`StaleObjectError`, which a typed `catch` takes:

<!-- source: test/fixtures/rails_typed_queries/src_haxe/reports/InvoiceReport.hx -->
```haxe
public static function rename(invoice:Invoice, number:String):String {
	return try {
		invoice.update({number: number});
		"saved";
	} catch (conflict:StaleObjectError) {
		"stale " + conflict.attemptedAction();
	}
}
```

## Association Readers

An association field of a model is a typed reader. The declared type names the
target model, and the metadata says what Rails can return:

| Declaration | Reader type | Reason |
| --- | --- | --- |
| `@:belongsTo` (or `optional: false`) with `BelongsTo<User>` | `User` | Rails requires the record. |
| `@:belongsTo({optional: true})` with `BelongsTo<User>` | `Null<User>` | Rails returns `nil` when the foreign key is empty. |
| `@:hasOne` with `HasOne<Profile>` | `Null<Profile>` | Rails returns `nil` when no row points at the owner. |
| `@:hasMany` with `HasMany<Todo>` | `Relation<Todo, ...>` | The same typed relation as `Todo.all()`. |

<!-- compile: action -->
```haxe
var ownerName = todo.user.name;
var open = user.todos.where({completed: false}).order(Todo.f.title.asc());
var openCount = user.todos.merge(Todo.incomplete()).count();
```

Generated Ruby:

```ruby
owner_name = todo.user.name
open = user.todos.where(completed: false).order(title: :asc)
open_count = user.todos.merge(Todo.incomplete()).count()
```

A typo on the far side of an association is a compile error:
`todo.user.nmae` fails with `models.User has no field nmae`<!-- error: association-field-typo -->, and
`user.todos.where({titel: "ship"})` fails with `has extra field titel`<!-- error: relation-column-typo -->.

`Null<T>` readers follow the Haxe null-safety rule. In a class marked
`@:nullSafety(Strict)`, `post.reviewer.name` fails with
`Null safety: Cannot access "name" of a nullable value.`<!-- error: nullable-association --> until the code checks
the value:

<!-- source: test/fixtures/rails_association_traversal/src_haxe/controllers/AuthorReportsController.hx -->
```haxe
var reviewer = post.reviewer;
var reviewerName = reviewer == null ? "unreviewed" : reviewer.name;
```

Without `@:nullSafety`, Haxe does not enforce the check, as for any other
`Null<T>` value.

A relation is iterable. In HHX, `<for ${todo in user.todos}>` emits
`<% user.todos.each do |todo| %>`. In Haxe code, loop over the relation
directly:

<!-- compile: action -->
```haxe
var open = 0;
for (todo in user.todos.order(Todo.f.id.asc())) {
	if (todo.completed) {
		continue;
	}
	open++;
}
```

```ruby
open = 0
user.todos.order(id: :asc).each do |todo|
  if todo.completed
    next
  end
  open = (open + 1)
end
```

Haxe `continue`, `break` and `return` become Ruby `next`, `break` and `return`
in the block. A comprehension that collects one value for each row,
`[for (todo in user.todos) todo.title]`, emits `user.todos.map { |todo|
todo.title }`. The loop loads the rows once, when it starts. You do not need
`toArray()` to loop; call it when you want the loaded rows as an
`Array<Todo>`, for example to pass them to a view or to index them. `size()`
and `isEmpty()` emit Rails `size` and `empty?`.

Reading through an association in a loop runs one query per row unless the
relation preloads it. Use the association ref: `Todo.includes(Todo.a.user)`.

## Find Boundaries

`find(...)` uses the typed primary-key shape and returns the model:

```haxe
var loaded:Todo = Todo.find(1);
```

For relation values, `find(...)` accepts a typed scalar Rails ID:

```haxe
var relationLoaded:Todo = Todo.where({status: "open"}).find(1);
```

Static model `find(...)` remains the strongest path because the model macro can
infer the primary-key field type. Relation-level `find(...)` intentionally uses
`Int`/`String` overloads instead of `Dynamic`: it supports common Rails scalar
IDs while rejecting accidental object-shaped arguments and still emits direct
Rails `find(...)` calls without helper runtime. Carrying the exact primary-key
type through
`Relation<TModel, TCriteria>` needs one more type parameter on `Relation`, which
would break the type annotations of existing apps.

`findBy({...})` uses typed criteria and returns `Null<Todo>`:

```haxe
var foundBy:Null<Todo> = Todo.findBy({externalId: "ship-1"});
var relationFoundBy:Null<Todo> = Todo.where({title: "ship"}).findBy({completed: false});
```

Generated Ruby:

```ruby
Todo.find(1)
Todo.where(status: "open").find(1)
Todo.find_by(external_id: "ship-1")
Todo.where(title: "ship").find_by(completed: false)
```

## Existence And Counts

Use `exists({...})` when you need a typed Rails `exists?` check without loading a
record:

```haxe
var hasAssigned = Todo.exists({externalId: "assigned-1"});
var hasOpenAssigned = Todo
	.where({title: "assigned"})
	.exists({status: "open"});
```

Generated Ruby:

```ruby
Todo.exists?(external_id: "assigned-1")
Todo.where(title: "assigned").exists?(status: "open")
```

`exists(...)` uses the same criteria type as `where(...)` and `findBy(...)`, so
unknown fields and wrong value types fail during Haxe compilation.

Use `count()` for Rails-native counts on models or composed relations:

```haxe
var openCount = Todo.where({status: "open"}).count();
var totalCount = Todo.count();
```

Generated Ruby:

```ruby
Todo.where(status: "open").count()
Todo.count()
```

Use `first()` and `last()` when the query intentionally loads one nullable
record:

```haxe
var first:Null<Todo> = Todo.where({status: "open"}).first();
var last:Null<Todo> = Todo.last();
var assignedLast:Null<Todo> = Todo.where({title: "assigned"}).last();
```

Generated Ruby:

```ruby
Todo.where(status: "open").first()
Todo.last()
Todo.where(title: "assigned").last()
```

Use `offset(...)` when composing paginated Rails relations. It preserves the
same typed `Relation<TModel, TCriteria>` shape and requires an `Int`:

```haxe
var page = Todo.where({status: "open"}).offset(20).limit(10);
var fromModel = Todo.offset(5).where({completed: false});
```

Generated Ruby:

```ruby
Todo.where(status: "open").offset(20).limit(10)
Todo.offset(5).where(completed: false)
```

## Loading For Controllers And Templates

Keep relations lazy while composing query scopes. Convert to arrays only at the
boundary where RailsHx needs loaded records, such as controller locals:

```haxe
var todos = Todo
	.incomplete()
	.includes(Todo.a.user)
	.order(Todo.f.title.asc())
	.offset(20)
	.limit(10)
	.toArray();

ViewMacro.renderTemplate(this, template, {
	todos: todos,
	todoCount: todos.length
});
```

Generated Ruby:

```ruby
todos = Todo.incomplete().includes(:user).order(title: :asc).offset(20).limit(10).to_a()
```

That boundary is intentional: query code stays ActiveRecord-shaped, while
templates receive typed Haxe arrays.

## Typed Rails Scopes

Annotate a static model method with `@:railsScope` when it is part of the
model's Rails query API:

```haxe
@:railsScope
public static function incomplete() {
	return Todo.where({completed: false});
}

@:railsScope
public static function withStatus(status:String) {
	return Todo.where({status: status});
}

var scoped = Todo.incomplete().includes(Todo.a.user).limit(5);
var statusScoped = Todo.withStatus("open").order(Todo.f.title.asc()).limit(4);
```

The Haxe method body is type-checked like any other query code. Generated model
Ruby uses Rails-native scope macros:

```ruby
scope :incomplete, -> { where(completed: false) }
scope :with_status, ->(status) { where(status: status) }

Todo.incomplete().includes(:user).limit(5)
Todo.with_status("open").order(title: :asc).limit(4)
```

A default or optional argument is an optional argument of the Ruby lambda, so
Haxe code and Rails code can leave it out. A null argument gets the default, as
in every Haxe function:

```haxe
@:railsScope
public static function recent(count:Null<Int> = 5) {
	return Todo.order(Todo.f.id.desc()).limit(count);
}
```

```ruby
scope :recent, ->(count = 5) do
  count = 5 if count.nil?
  order(id: :desc).limit(count)
end
```

Use `@:railsDefaultScope` only for deliberate Rails default scopes:

```haxe
@:railsDefaultScope
public static function orderedByTitle() {
	return Todo.order(Todo.f.title.asc());
}
```

Generated Ruby:

```ruby
default_scope -> { order(title: :asc) }
```

Use ordinary static methods for class helpers that should remain `def self.*`.
Use `@:railsScope` for composable query scopes that Rails developers should see
as `scope :name`.

Active Record's `scope` raises ArgumentError when the model loads for a name
that it reserves for a class method: `new`, `allocate`, `name`, `superclass`,
`private`, `public`, and `protected`. The compiler checks the scope name (the
`@:railsScope("...")` argument or the method name) against that list and stops
with [`RHX2023`](diagnostic-codes.md). Rails also refuses the name of another
Active Record class method, such as `all`; that case is not checked yet.

## Current Limits

The current query slice intentionally covers the common Rails relation path:

- Typed criteria for flat model columns and nested association filters.
- Typed association refs for `includes`, `preload`, `joins`, `leftJoins`, and `eagerLoad`.
- Typed columns, orders, group keys, and aggregates of joined models.
- Typed subqueries through `whereAssociationIn`.
- `unscope`, `only`, `except`, `strictLoading`, and a typed `StaleObjectError`.
- Typed association readers: `todo.user.name`, `user.todos.where(...)`.
- Typed null relations through `none`.
- Typed Rails query helpers through Haxe casing, such as `reverseOrder()` and `readOnly()`.
- Typed relation composition through `or` and `merge`, and `and` and `or` of two comparisons.
- Typed field refs and fluent expressions for `order`, predicates, aggregates, and `having`.
- Typed transactions and pessimistic locks.
- Typed Rails scope/default-scope declarations.
- `limit`, `offset`, `first`, `find`, `findBy`, `create`, and `toArray`.
- Relation criteria checks that persist through assigned relation variables.

These Rails APIs have no typed form yet: `references` (`eagerLoad` makes the same
join), `merge` of a scope of another model (use `whereAssociationIn`), and SQL
functions other than `lower` and the aggregates. For a part of a date, use
`whereBetween` with the first and the last time.
Prefer small typed externs or typed wrapper methods at the boundary rather than
raw strings or `__ruby__` in app code.

## Example And Tests

See `examples/active_record_model` for the focused query fixture and
`examples/todoapp_rails/src/controllers/TodosController.hx` for controller-boundary
usage with `toArray()`.

Run:

```bash
npm run test:negative -- rails_queries rails_models
npm run test:snapshots
npm run test:active-record-model
REQUIRE_RAILS=1 npm run test:active-record-result-runtime
```

`test:negative` owns the queries that must not compile, and `test:snapshots`
owns the generated Ruby. The model command executes the populated SQLite adapter
fixture when ActiveRecord is already available. The `REQUIRE_RAILS=1` command is
the fail-closed runtime contract used by canonical Rails CI and installs the
verified dependencies when needed.
