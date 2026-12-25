# RailsHx Multi-Field Projection And Grouping Design

This design locks the v1 direction for typed ActiveRecord multi-field
projection, selected grouped aggregate projections, and grouped counts. It
follows the existing RailsHx query contract: Haxe authoring stays typed,
generated Ruby stays Rails-shaped, and field identity flows through generated
`Field<TModel, TValue>` refs plus typed `Aggregate.*` expressions.
For the underlying expression/predicate/Arel boundary, see
[RailsHx Query Expression Design](railshx-query-expression-design.md).

## Goals

- Keep app code Rails-shaped, but replace string/symbol column lists with typed
  field refs.
- Preserve Haxe IntelliSense and compile-time owner checks for projection and
  grouping fields and aggregate expressions.
- Emit normal ActiveRecord query calls such as `pluck(:id, :title)`,
  `group(:status).pluck(:status, arel_table[:id].count)`, and
  `group(:status).count`.
- Keep v1 narrow: one model owner, generated field refs and typed aggregate
  expressions only, no arbitrary SQL expression DSL, no joins-across-models
  projection typing.

## Chosen Public API

Use macro facades instead of relation methods for multi-field features whose
return types depend on object-literal keys or field value types.

```haxe
import rails.active_record.Aggregate;
import rails.active_record.Group;
import rails.active_record.Projection;

var rows:Array<{id:Int, title:String}> = Projection.pluck(
	Todo.where({status: "open"}),
	{id: Todo.f.id, title: Todo.f.title}
);

var rowsFromModel:Array<{id:Int, title:String}> = Projection.pluck(
	Todo,
	{id: Todo.f.id, title: Todo.f.title}
);

var counts:haxe.ds.StringMap<Int> = Group.count(Todo.all(), Todo.f.status);

var groupedRows:Array<{status:String, todoCount:Int}> = Projection.group(
	Todo.where({status: "open"}),
	Todo.f.status,
	{status: Todo.f.status, todoCount: Aggregate.count(Todo.f.id)}
);
```

### Projection API

`Projection.pluck(source, spec)` is the v1 multi-field projection API.

- `source` accepts either a `@:railsModel` class expression such as `Todo` or a
  `Relation<TModel, TCriteria>`.
- `spec` must be an object literal whose values are generated field refs owned
  by the same model.
- The returned row type is an anonymous object matching the spec keys and field
  value types.
- Spec keys are output names. Field refs decide Rails column names.

Generated Ruby must keep ActiveRecord visible:

```ruby
Todo.where(status: "open").pluck(:id, :title).map do |projection_row|
  projection_values = (projection_row.is_a?(Array) ? projection_row : [projection_row])
  {"id" => projection_values[0], "title" => projection_values[1]}
end
```

The inline row shaper returns Ruby hashes with string keys so generated Haxe
anonymous-object field access stays compatible with the existing Ruby target
object representation without requiring the shared HXRuby runtime.

### Grouped Aggregate Projection API

`Projection.group(source, field, spec)` is the v1 selected grouped aggregate
row API.

- `source` accepts either a `@:railsModel` class expression or
  `Relation<TModel, TCriteria>`.
- `field` is the grouped field and must be owned by the same model as the
  source.
- `spec` must be a non-empty object literal whose values are the grouped field
  or typed `Aggregate.*` expressions from the same model.
- The returned row type is an anonymous object matching the spec keys and value
  types, for example `Array<{status:String, todoCount:Int}>`.
- v1 rejects arbitrary non-grouped field refs so RailsHx does not emit invalid
  SQL behind a nice-looking Haxe type.

Generated Ruby keeps ActiveRecord and Arel visible:

```ruby
Todo.where(status: "open").group(:status).pluck(:status, Todo.arel_table[:id].count).map do |projection_row|
  projection_values = (projection_row.is_a?(Array) ? projection_row : [projection_row])
  {"status" => projection_values[0], "todoCount" => projection_values[1]}
end
```

### Grouped Count API

`Group.count(source, field)` is the v1 grouped-count API.

- `source` accepts either a `@:railsModel` class expression or
  `Relation<TModel, TCriteria>`.
- `field` must be a generated `Field<TModel, TValue>` owned by the same model.
- Return type depends on the field value type:
  - `Field<TModel, String>` returns `haxe.ds.StringMap<Int>`.
  - `Field<TModel, Int>` returns `haxe.ds.IntMap<Int>`.
  - An enum abstract of `String` or `Int` returns `Map<TStatus, Int>`.
  - A Haxe map cannot hold a `Bool`, a date, or a null key. Use
    `Projection.group`, which returns rows and takes every key type.

Generated Ruby:

```ruby
Todo.where(status: "open").group(:status).count().each_with_object(Haxe::Ds::StringMap.new()) { |entry, map| map.set(entry[0].to_s(), entry[1].to_i()) }
```

The inline map shaper converts Rails' hash result into the Haxe map
implementation expected by the return type. Rails builds intentionally omit
the general generated Haxe std dependency graph, so grouped-count use also
installs the focused `runtime/hxruby/maps.rb` ABI. A generated Rails initializer
loads that reviewed runtime before app code; projects that never use grouped
counts do not receive it.

## Validation And Failures

These must fail during Haxe compilation:

```haxe
Projection.pluck(Todo, {id: User.f.id});
Projection.pluck(Todo.where({status: "open"}), {id: Todo.f.id, name: User.f.name});
Projection.pluck(Todo, {});
Projection.group(Todo, Todo.f.status, {status: Todo.f.status, userCount: Aggregate.count(User.f.id)});
Projection.group(Todo, Todo.f.status, {status: Todo.f.status, todoCount: "COUNT(*)"});
Projection.group(Todo, Todo.f.status, {title: Todo.f.title, todoCount: Aggregate.count(Todo.f.id)});
Group.count(Todo, User.f.name);
Group.count(Todo, Todo.f.completed); // a Bool key needs Projection.group
```

Implementation should produce clear macro errors:

- Projection specs must be non-empty object literals.
- Projection fields must be generated RailsHx model field refs.
- Grouped projection specs must use the grouped field or typed aggregate
  expressions.
- Every projection/group field must belong to the source model, or to a model
  that the source expression joins with `joins` or `leftJoins`.
- Group count only supports key types with an implemented Haxe map target.

## Implementation Notes

- Add `std/rails/active_record/Projection.hx` and
  `std/rails/active_record/Group.hx` as macro facades.
- Add compiler lowering for the macro-emitted internal calls, not app-facing raw
  Ruby escapes.
- Reuse existing field-ref metadata extraction (`@:railsField`) and owner typing
  patterns from `ParamsMacro`/`ModelMacro`.
- Keep result shaping inline when Ruby can express it directly; add runtime
  helpers only when the compiler cannot preserve semantics with idiomatic Ruby.
- Keep single-field `select`, `pluck`, `minimum`, and `maximum` unchanged.

## Implementation Beads

All three implementation beads are closed:

- `haxe.ruby-4fa`: `Implement RailsHx named multi-field Projection.pluck`
- `haxe.ruby-fbw`: `Implement RailsHx typed Group.count`
- `haxe.ruby-lbt`: `Document RailsHx projection and grouped count query APIs`

Each implementation bead updated `examples/active_record_model`, generated
Ruby smoke assertions, negative compile cases, snapshots, query docs, and package
inventory.

## Joined Models

`haxe_ruby-5ef1.42` added columns and aggregates of joined models, more than one
group column, and `Projection.aggregate`. The user guide is
[Queries Over More Than One Model](railshx-query-guide.md#queries-over-more-than-one-model).
The decisions are:

- The macro reads the joins from the source expression (`rails.macros.QueryRefs`).
  A type parameter for the joins would change every `Relation` annotation, and a
  runtime check would come too late. So a relation in a variable needs its join
  again in the call. Rails makes one SQL join of the two.
- A joined column is `customer: :name`, an association hash that Rails 7.2 does not accept, and not
  `"customers.name"`. Rails gives the joined table an alias when
  `where(customer: {...})` is in the query, and only the hash form follows it.
- An aggregate is an Arel node, and Arel names the table. It is thus an error
  for an association that does not have the name of its table.
- Null follows the SQL result: a left join, a nullable column, and a total of no
  rows give `Null<T>`. A count and a sum are 0.
- `rails.macros.QuerySpec` selects a conversion for a value whose Ruby type
  depends on the database, and `RailsQueryRows` emits it. A grouped `Int`
  aggregate of the source model has it too: PostgreSQL gives such an average as
  a decimal.
