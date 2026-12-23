# ActiveRecord Model And Query Example

Typed ActiveRecord queries. The Haxe code reads like Rails query code, and the
compiler checks column names, value types and association owners. The emitted
Ruby is ordinary ActiveRecord.

For the full list of query shapes and their Ruby output, read
[`docs/railshx-query-guide.md`](../../docs/railshx-query-guide.md).

## The Mistake It Prevents

A `where` on a column the model does not have, a value of the wrong type, or
an association that belongs to another model.

In a plain Rails app, an unknown column raises `ActiveRecord::StatementInvalid`
when the query runs, and Rails casts a value of the wrong type without an
error. (`npm run test:plain-rails-claims` checks this.)

Try it: in `Main.hx`, change `.where({completed: false})` to
`.where({completed: "no"})`. The compile fails. The useful line is inside a
"Could not find a suitable overload" list:

<!-- error: query-value-type -->
```text
String should be Null<Bool>
```

These calls also fail to compile:

<!-- compile: query rejected -->
```haxe
Todo.where({missing: "nope"});
Todo.where({status: "open"}).or(User.where({name: "owner"}));
Todo.includes(User.a.todos);
Todo.find("nope");
Todo.where({status: "open"}).offset("nope");
Projection.pluck(Todo, {id: User.f.id});
Group.count(Todo, Todo.f.completed);
```

## Query Shapes

`Main.hx` holds these shapes and more. This list is shortened.

```haxe
var allOpen = Todo.all().where({status: "open"}).order(Todo.f.title.asc()).limit(3);
var distinctOpen = Todo.distinct().where({status: "open"});
var notDone = Todo.whereNot({status: "done"}).limit(8);
var openOrDoneByField = Todo.whereIn(Todo.f.status, ["open", "done"]);
var notArchivedCount = Todo.whereNotIn(Todo.f.status, ["archived"]).count();
var firstTen = Todo.whereBetween(Todo.f.id, 1, 10).order(Todo.f.id.asc());
var outsideFirstTen = Todo.whereNotBetween(Todo.f.id, 1, 10).limit(3);
var afterFirst = Todo.whereGt(Todo.f.id, 1);
var notSmall = Todo.whereNotLte(Todo.f.id, 10).limit(3);
var lowerShip = Todo.where(Todo.f.title.lower().eq("ship")).limit(2);
var missingNotes = Todo.whereNull(Todo.f.notes).limit(3);
var anyWithNotes = Todo.whereNotNull(Todo.f.notes).limit(3);
var emptyOpen = Todo.none().where({status: "open"});
var reverseOpen = Todo.reverseOrder().where({status: "open"}).limit(2);
var readonlyOpen = Todo.readOnly().where({status: "open"}).limit(2);
var lockedOpen = Todo.lock().where({status: "open"}).limit(1);
var explicitLock = Todo.where({title: "assigned"}).lock(Lock.forUpdate()).first();
var transactionCount:Int = Todo.transaction(function() {
	return Todo.where({status: "open"}).count();
}, {requiresNew: true, isolation: TransactionIsolation.serializable()});
var openOrDone = Todo.where({status: "open"}).or(Todo.where({status: "done"}));
var mergedOpen = Todo.where({status: "open"}).merge(Todo.where({completed: false}));
var staticReordered = Todo.reorder(Todo.f.title.desc()).limit(4);
var multiOrdered = Todo.order(Order.many([Todo.f.title.asc(), Todo.f.id.desc()]));
var staticRewhere = Todo.rewhere({completed: true}).limit(1);
var selected = Todo.select(Todo.f.title).where({status: "open"});
var page = Todo.where({status: "open"}).offset(20).limit(10);

var found = Todo.includes(Todo.associations.user).joins(Todo.a.user);
var nested = Todo.includes(Association.nested(Todo.a.user, User.a.todos));
var nestedCriteria = Todo.joins(Todo.a.user).where({user: {name: "owner"}});
var logs = AuditLog.where({eventCount: 1}).order(AuditLog.f.eventCount.desc());

var assigned = Todo.where({title: "assigned"});
var relationLoaded:Todo = assigned.find(1);
var hasAssigned = Todo.exists({externalId: "assigned-1"});
var totalCount = Todo.count();
var last:Null<Todo> = Todo.last();
var titles:Array<String> = Todo.pluck(Todo.f.title);
var minId:Null<Int> = Todo.minimum(Todo.f.id);
var rows:Array<{id:Int, title:String}> = Projection.pluck(Todo.where({status: "open"}), {id: Todo.f.id, title: Todo.f.title});
var grouped = Projection.group(Todo.where({status: "open"}), Todo.f.status, {status: Todo.f.status, todoCount: Todo.f.id.count()});
var statusCounts = Group.count(Todo.where({status: "open"}), Todo.f.status);
var busy = Group.countHaving(Todo.where({status: "open"}), Todo.f.status, Todo.f.id.count().gt(1));

var scoped = Todo.incomplete().includes(Todo.a.user).limit(5);
var statusScoped = Todo.withStatus("open").limit(4);
```

`Todo.f.title` and `Todo.a.user` are short forms of `Todo.fields.title` and
`Todo.associations.user`. They are typed tokens, not model instances. The
compiler turns them into Rails symbols and hash keys:

```ruby
Todo.all().where(status: "open").order(title: :asc).limit(3)
Todo.where.not(status: "done").limit(8)
Todo.includes({user: :todos})
Todo.joins(:user).where(user: {name: "owner"})
```

The model constant is `Todo` in `app/models/todo.rb`. A build that sets
`reflaxe_ruby_rails_output_root` uses the legacy single-root layout, where the
constant keeps its Haxe package: `Models::Todo.where.not(status: "done")`.

Raw SQL needs an explicit, searchable call: `whereSql(Sql.unsafeWhere(...))`
or `orderSql(Sql.unsafeOrder(...))`. A plain String passed to `where` or
`order` does not compile.

`models/Todo.hx` declares the scopes `incomplete` and `withStatus` with
`@:railsScope`, and a default order with `@:railsDefaultScope`. The model emits
`scope :with_status, ->(status) { where(status: status) }` and
`default_scope -> { order(title: :asc) }`.

## Run It

```bash
npm run test:active-record-model
```

This runs typed queries against ActiveRecord. The mistakes that must not compile,
with the text of each error, are in `test/fixtures/negative/rails_queries` and
`test/fixtures/negative/rails_models`. Run them with:

```bash
npm run test:negative -- rails_queries rails_models
```

The reviewed output is in `test/snapshots/m1/active_record_model`
(`app/models/todo.rb`, `app/lib/railshx/generated/main.rb`).
