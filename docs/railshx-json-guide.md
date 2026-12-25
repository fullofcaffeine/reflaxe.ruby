# RailsHx JSON API Guide

A JSON response is a Haxe typedef. The typedef is the list of the fields that the
client gets, and a client in Haxe reads the response with the same typedef.

## A Record

```haxe
// shared/TodoJson.hx: no Rails in it, so a browser can use it.
typedef TodoJson = {
	var id:Int;
	var title:String;
	var ?dueOn:String;
	var user:{name:String};
}
```

```haxe
import rails.macros.ControllerDsl.*;

public function show():Void {
	var todo = Todo.find(params().route("id"));
	render({json: asJson(todo, TodoJson)});
}

public function index():Void {
	render({json: asJson(Todo.incomplete(), TodoJson)});
}
```

```ruby
def show()
  todo = Todo.find(self.params()[:id])
  self.render(json: {"id" => todo.id, "title" => todo.title, "dueOn" => todo.due_on&.iso8601, "user" => {"name" => todo.user.name}})
end

def index()
  self.render(json: Todo.incomplete().includes(:user).map { |todo| {"id" => todo.id, "title" => todo.title, "dueOn" => todo.due_on&.iso8601, "user" => {"name" => todo.user.name}} })
end
```

There is no serializer class and no code at runtime other than this.

What plain Rails does not give you:

- **No column by accident.** `render json: todo` sends every column, also the ones of a
  later migration. Here a column reaches the client only when the typedef names it.
- **Names are checked.** `render json: todo, only: [:titel]` sends `{}` and says nothing.
  Here a wrong name, a wrong type, and a missing `null` do not compile.
- **No query for each row.** `asJson` reads the associations from the typedef and adds
  `includes` for them.
- **Values have their type.** Rails sends a `decimal` column as the text `"10.1"`. When
  the typedef says `Float`, the client gets the number `10.1`.

### What A Field Can Be

| Field of the typedef | Value |
| --- | --- |
| The name of a column | The column. |
| `String`, for a `ruby.Date` or `TimeWithZone` column | ISO 8601, the text that Rails sends: `2026-01-02`, `2026-01-02T03:04:05.000Z`. |
| `Float`, for a `decimal` column | A number. |
| The name of a public method of the model without arguments | Its result: `priorityLabel:String`. |
| A structure, for `belongsTo` or `hasOne` | The fields of that record, or null. |
| `Array` of a structure, for `hasMany` | One structure for each record. |

The JSON has the names of the typedef. For an API with Ruby names, write `due_on` in
the typedef: it also finds the column `dueOn`.

### A Wrong Field

The compiler checks each field:

<!-- error: json-field -->
```text
[RHX2072] ProjectJson.budgett: Project has no column, association or method "budgett". Did you mean "budget"?
```

A field must allow null (`var ?dueOn:String`) when its column, method or association does.

### Lists And Pages

`asJson` takes a record, a relation, or an array of records. It does not take an array
when the typedef has an association, because the records of an array would each run a
query. Give it the relation, without `toArray()`.

`asJson` gives an ordinary typed value. Put it in another structure for a page:

```haxe
render({json: {todos: asJson(todos.limit(20).offset(20 * page), TodoJson), total: todos.count()}});
```

For a value that is not on the model, write the structure by hand:

```haxe
var rows:Array<BoardRow> = [for (board in boards) {title: board.title, openCount: counts[board.id]}];
render({json: rows});
```

By hand, a `decimal` column stays the text that Rails makes of it. Only `asJson` knows
the column.

## Other Values

`render({json: value})` checks the type of any value. These arrive as Haxe has them:
structures, `String`, numbers, `Bool`, `Array`, `haxe.DynamicAccess`, enum abstracts, and
null. `ruby.Date` and `TimeWithZone` arrive as ISO 8601 text.

These compile with a warning, because the client gets something else:

| Value | The client gets | Write |
| --- | --- | --- |
| A model or a relation (`RHX2070`) | Every column, also `password_digest` | `asJson(user, UserJson)` |
| `Map` (`RHX2071`) | `{"data":{...}}` | `haxe.DynamicAccess` |
| An enum | `{"__hx_tag":"Open",...}` | An enum abstract over `String` |
| A Haxe `Date` | `{"native_time":...}` | `ruby.Date`, `TimeWithZone`, or a `String` |
| `haxe.io.Bytes`, `haxe.Int64` | The parts of the object | A `String` |
| A class instance | Ruby names: `open_count` for `openCount` | A structure |
| A function | `{}` | Its result |

`-D reflaxe_ruby_strict_json` makes the warnings errors, and also refuses `Dynamic` and a
type parameter. We recommend it for a new API.

A class or a model with a method `asJson` or `serializableHash` gives no warning. Rails
calls that method, so the author decides what the client gets. Devise adds such a method
in Ruby, which Haxe does not see: it removes `encrypted_password`, and the warning still
comes.

A method of your own that takes any payload declares it as `RenderJson`. Haxe then
checks the value of each call:

```haxe
function respond(body:RenderJson, status:Status):Void {
	render({json: body, status: status});
}
```

Rails sends a `String` as it is, because it expects JSON text. `render({json: "saved"})`
is not JSON. Write `render({json: {message: "saved"}})`.

## Errors And Statuses

```haxe
typedef ErrorsJson = {errors:Array<String>};

if (!todo.save()) {
	var body:ErrorsJson = {errors: errors(todo).fullMessages()};
	render({json: body, status: Status.unprocessableEntity});
	return;
}
head(Status.noContent);
```

```ruby
if (!todo.save())
  body = {"errors" => todo.errors.full_messages()}
  self.render(json: body, status: :unprocessable_entity)
  return
end
self.head(:no_content)
```

`errors` comes from `import rails.active_record.ModelErrors.errors;`.

## The Client

```haxe
import js.Browser.window;
import shared.TodoJson;

window.fetch("/todos.json").then(response -> response.json()).then((todos:Array<TodoJson>) -> {
	for (todo in todos) {
		trace(todo.title);
	}
});
```

A renamed field in `TodoJson` is now a compile error in the controller and in the
client. `Json.parse` and `response.json()` do not check the text, so use this for your
own server and its current version. Haxe does not connect the URL to the typedef.

A typedef for both sides has no `ruby.Date` and no model in it. Use `String` for a date.

## Limits

There is no typed form for these: a request body with another shape than the params of
a model, a pagination helper, JSON:API links, `jbuilder`, and a cache of each row
(`Rails.cache` can hold the structures; see the [Cache Guide](railshx-cache-guide.md)).
`asJson` reads whole rows. It does not add `select`, because a method of the model can
use another column. A method that runs a query, such as a `count`, still runs it for
each row.
